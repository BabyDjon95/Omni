import AppKit
import AVFoundation
import Speech

/// Потокобезопасная коробка текущего recognition request: audio-tap
/// продолжает работать при перезапуске распознавания после паузы.
private final class AudioRequestBox: @unchecked Sendable {
    private let lock = NSLock()
    private var request: SFSpeechAudioBufferRecognitionRequest?

    func set(_ request: SFSpeechAudioBufferRecognitionRequest?) {
        lock.lock()
        self.request = request
        lock.unlock()
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        lock.lock()
        let request = self.request
        lock.unlock()
        request?.append(buffer)
    }
}

/// Диктовка: AVAudioEngine -> SFSpeechRecognizer.
/// Класс @MainActor. Колбэки recognitionTask/tap приходят на фоновых
/// очередях — они НИКОГДА не захватывают self напрямую: текст/ошибки
/// уходят через статические nonisolated helper'ы и применяются на main.
@MainActor
final class DictationEngine: ObservableObject {
    @Published var isRecording = false
    @Published var editableText = ""
    @Published var errorMessage: String?
    @Published var authorizationStatus: SFSpeechRecognizerAuthorizationStatus = .notDetermined
    @Published var micGranted = false
    @Published var isOnDeviceSupported = false
    /// RMS-уровень микрофона (0–1) для волны в оверлее.
    @Published var micLevel: Float = 0
    /// Момент старта записи — для таймера в оверлее.
    @Published var startedAt: Date?

    @Published var glossary = GlossaryStore()

    /// История прошлых диктовок (текст, время, длительность).
    let history = DictationHistoryStore()

    /// Вызывается при любой остановке записи (хоткея, кнопки, isFinal).
    /// Используется для автоскрытия плашки — движок не зависит от UI.
    var onStop: (() -> Void)?

    let settings: AppSettings

    private let audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var activeRecognizer: SFSpeechRecognizer?
    private var requestBox: AudioRequestBox?
    /// Накопленный текст прошлых chunk'ов (паузы не стирают сказанное).
    private var committedText = ""
    /// Текущий chunk распознавания.
    private var currentChunkText = ""
    private var hasCurrentChunk = false
    private var lastChunkEnd: Double = 0
    private var chunkID = 0
    /// Токен текущей сессии: поздние колбэки Speech после cancel()
    /// (он присылает ошибку) отбрасываются сравнением с текущим токеном.
    private var sessionID: Int = 0
    /// Снимок активного поля на старте записи: контекст для регистра и
    /// прямая вставка через Accessibility API при остановке.
    private var fieldContext: ActiveFieldService.Context?
    /// Локальная модель: сюда пишется аудио с микрофона, пока идёт запись.
    private var localBox: AudioPCMBox?
    private var localModelPath: String?
    /// Запись остановлена, но локальная модель ещё распознаёт аудио.
    private var pendingLocalTranscription = false
    /// Периодическое промежуточное распознавание во время локальной записи.
    private var partialTask: Task<Void, Never>?
    private var partialInFlight = false

    init(settings: AppSettings) {
        self.settings = settings
        authorizationStatus = SFSpeechRecognizer.authorizationStatus()
        // Синхронизируем микрофон при старте: иначе первое нажатие хоткея
        // тратится только на запрос разрешения и запись не начинается.
        micGranted = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    }

    // Запрос разрешения — в nonisolated helper: колбэк TCC приходит на фоновой
    // очереди, а continuation из @MainActor-метода падает с
    // dispatch_assert_queue при resume из другого потока.
    private nonisolated static func requestSpeechAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
    }

    func requestPermissions() async {
        let status = await Self.requestSpeechAuthorization()
        authorizationStatus = status
        if status != .authorized {
            errorMessage = L("Нет разрешения на распознавание речи. Разрешите его в Системных настройках → Конфиденциальность → Речь.")
        }
        guard status == .authorized else { return }
        let mic = await AVCaptureDevice.requestAccess(for: .audio)
        micGranted = mic
        if !mic {
            errorMessage = L("Нет доступа к микрофону. Разрешите его в Системных настройках → Конфиденциальность → Микрофон.")
        }
        let localeID = settings.localeIdentifier
        let recognizer = SFSpeechRecognizer(locale: Locale(identifier: localeID))
            ?? SFSpeechRecognizer(locale: Locale(identifier: "ru-RU"))
            ?? SFSpeechRecognizer(locale: Locale.current)
        let onDevice = recognizer?.supportsOnDeviceRecognition ?? false
        isOnDeviceSupported = onDevice
    }

    /// Устанавливает AVAudioNode tap. nonisolated: замыкание tap'а вызывается
    /// на realtime-очереди AVAudioEngine и не должно нести @MainActor-изоляцию.
    private nonisolated static func installTap(on input: AVAudioInputNode,
                                               requestBox: AudioRequestBox,
                                               onLevel: @escaping @Sendable (Float) -> Void) {
        let format = input.outputFormat(forBus: 0)
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            requestBox.append(buffer)
            // RMS-уровень для волны в оверлее (только чтение буфера).
            if let channelData = buffer.floatChannelData?[0] {
                let count = Int(buffer.frameLength)
                var sum: Float = 0
                for i in 0..<count { sum += channelData[i] * channelData[i] }
                onLevel(sqrtf(sum / Float(max(1, count))))
            }
        }
    }

    /// Создаёт SFSpeechRecognitionTask. Колбэк вызывается Speech на фоновой
    /// очереди — поэтому метод nonisolated и колбэк не захватывает self:
    /// он только извлекает сегменты/ошибку и вызывает onText/onError.
    private nonisolated static func makeRecognitionTask(
        recognizer: SFSpeechRecognizer,
        request: SFSpeechAudioBufferRecognitionRequest,
        onText: @escaping @Sendable ([GlossaryStore.Segment], Bool) -> Void,
        onError: @escaping @Sendable (String) -> Void
    ) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, error in
            if let error {
                onError(LF("Ошибка распознавания: %@", error.localizedDescription))
                return
            }
            guard let result else { return }
            let segments = result.bestTranscription.segments.map { seg in
                GlossaryStore.Segment(text: seg.substring, start: seg.timestamp, duration: seg.duration)
            }
            onText(segments, result.isFinal)
        }
    }

    /// Состояние клавиши для режимов hold: когда нажата и когда начали.
    private var holdKeyCode: UInt32?
    private var holdStartedAt: Date?
    private var releaseWatcher: Timer?
    /// Клавишу отпустили до того, как запись успела стартовать
    /// (например, пока ждали разрешение) — остановим сразу после старта.
    private var pendingReleaseStop = false

    /// Точка входа для горячей клавиши: применяет режим активации
    /// (toggle / push-to-talk / hold-or-toggle) по образцу Handy.
    func handleHotKeyPress() {
        switch settings.dictationActivation {
        case .toggle:
            toggle()
        case .pushToTalk:
            if !isRecording {
                pendingReleaseStop = false
                beginHold()
                _start()
            }
        case .holdOrToggle:
            if isRecording && holdKeyCode != nil {
                // Ключ всё ещё удерживается — это автоповтор, игнорируем.
                return
            }
            if isRecording {
                // Запись была заблокирована (tap) — следующее нажатие останавливает.
                _stop()
            } else {
                beginHold()
                _start()
            }
        }
    }

    /// Точка входа для отпускания клавиши (опрос keyState в фоне).
    func handleHotKeyRelease() {
        switch settings.dictationActivation {
        case .toggle:
            break // отпускание в toggle игнорируется
        case .pushToTalk:
            if isRecording {
                _stop()
            } else {
                // Отпустили раньше, чем началась запись — запомним.
                pendingReleaseStop = true
            }
        case .holdOrToggle:
            guard isRecording, let startedAt = holdStartedAt else { return }
            let heldMs = Int(Date().timeIntervalSince(startedAt) * 1000)
            if heldMs >= settings.holdThresholdMs {
                // Длинный hold — push-to-talk: отпускание останавливает.
                _stop()
            } else {
                // Короткий tap — блокируем до следующего нажатия.
                holdKeyCode = nil
            }
        }
    }

    private func beginHold() {
        holdKeyCode = settings.binding(for: .dictation)?.keyCode
        holdStartedAt = Date()
        stopReleaseWatcher()
        // Опрос состояния клавиши — в nonisolated helper: Timer не @MainActor,
        // а release определяется по CGEventSource.keyState каждые 30 мс.
        releaseWatcher = Self.makeReleaseWatcher(
            keyCode: holdKeyCode ?? 0,
            onRelease: { [weak self] in
                Task { @MainActor in
                    guard let self, self.holdKeyCode != nil else { return }
                    self.handleHotKeyRelease()
                    self.stopReleaseWatcher()
                }
            })
    }

    private nonisolated static func makeReleaseWatcher(
        keyCode: UInt32,
        onRelease: @escaping @Sendable () -> Void
    ) -> Timer {
        let timer = Timer(timeInterval: 0.03, repeats: true) { _ in
            if !Self.isKeyDown(keyCode) {
                onRelease()
            }
        }
        // .common — чтобы опрос не вставал во время трекинга меню/модальных окон.
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }

    /// Зажата ли клавиша: обычные — по keyState, модификаторы — ещё и по
    /// flagsState (для клавиш-модификаторов keyState может не срабатывать).
    private nonisolated static func isKeyDown(_ keyCode: UInt32) -> Bool {
        if CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(keyCode)) { return true }
        if let mask = KeyBindingDisplay.modifierFlagMask(for: keyCode) {
            return CGEventSource.flagsState(.combinedSessionState).contains(mask)
        }
        return false
    }

    private func stopReleaseWatcher() {
        releaseWatcher?.invalidate()
        releaseWatcher = nil
    }

    func toggle() {
        if isRecording {
            _stop()
        } else {
            pendingReleaseStop = false
            _start()
        }
    }

    func start() {
        _start()
    }

    func stop() {
        _stop()
    }

    /// Отмена записи (крестик на плашке): остановить без копирования,
    /// вставки и обработки текста. Текст сессии отбрасывается.
    func cancelRecording() {
        guard isRecording || pendingLocalTranscription else { return }
        stopReleaseWatcher()
        holdKeyCode = nil
        holdStartedAt = nil
        pendingReleaseStop = false
        pendingLocalTranscription = false
        sessionID += 1
        isRecording = false
        _cleanup()
        editableText = ""
        fieldContext = nil
        onStop?()
    }

    private func _start() {
        errorMessage = nil
        startedAt = Date()
        micLevel = 0
        // Новый сеанс начинается с чистого листа: прошлый текст не должен
        // уйти повторно в буфер и в активное поле при остановке.
        editableText = ""
        committedText = ""
        currentChunkText = ""
        hasCurrentChunk = false
        lastChunkEnd = 0
        chunkID = 0
        sessionID += 1
        pendingLocalTranscription = false
        // Выбранная и уже скачанная модель — распознаём локально, без Speech.
        let localPath = ModelManager.shared.installedSelectedModelPath(settings: settings)
        if localPath == nil {
            guard authorizationStatus == .authorized else {
                Task { await self.requestPermissions(); if self.authorizationStatus == .authorized { self._start() } }
                return
            }
        }
        guard micGranted else {
            Task {
                if localPath != nil {
                    let granted = await AVCaptureDevice.requestAccess(for: .audio)
                    self.micGranted = granted
                    if granted { self._start() }
                } else {
                    await self.requestPermissions()
                    if self.micGranted { self._start() }
                }
            }
            return
        }
        if let localPath {
            startLocal(path: localPath)
            return
        }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: settings.localeIdentifier))
                ?? SFSpeechRecognizer(locale: Locale(identifier: "ru-RU"))
                ?? SFSpeechRecognizer(locale: Locale.current),
              recognizer.isAvailable else {
            errorMessage = L("Распознавание речи недоступно. Проверьте сеть / скачайте языковую модель в Системных настройках → Речь.")
            return
        }

        activeRecognizer = recognizer
        let box = AudioRequestBox()
        requestBox = box
        // Запоминаем поле, в котором начата диктовка: по нему определяем
        // регистр первой буквы и вставляем текст напрямую через AX.
        fieldContext = ActiveFieldService.shared.context()

        // Установка tap'а — в nonisolated helper: замыкание tap'а внутри
        // @MainActor-метода наследует изоляцию и realtime-поток роняет
        // процесс (dispatch_assert_queue), даже без захвата self.
        Self.installTap(on: audioEngine.inputNode, requestBox: box) { [weak self] level in
            Task { @MainActor in
                guard let self, self.isRecording else { return }
                self.micLevel = level
            }
        }

        let session = sessionID
        startRecognitionChunk(session: session)

        do {
            audioEngine.prepare()
            try audioEngine.start()
            isRecording = true
            muteSystemAudioIfNeeded()
            if pendingReleaseStop {
                pendingReleaseStop = false
                _stop()
                return
            }
        } catch {
            errorMessage = LF("Не удалось запустить микрофон: %@", error.localizedDescription)
            _cleanup()
        }
    }

    /// Глушит системный вывод на время диктовки (если включено в настройках).
    private func muteSystemAudioIfNeeded() {
        guard settings.muteOtherAudio else { return }
        SystemAudioMuter.shared.mute()
    }

    /// Старт записи под локальную модель: тот же tap, но PCM копится
    /// в AudioPCMBox, а модель прогревается в фоне, пока пользователь говорит.
    private func startLocal(path: String) {
        activeRecognizer = nil
        fieldContext = ActiveFieldService.shared.context()
        let inputFormat = audioEngine.inputNode.outputFormat(forBus: 0)
        let box = AudioPCMBox(sourceRate: inputFormat.sampleRate)
        localBox = box
        localModelPath = path
        Self.installLocalTap(on: audioEngine.inputNode, box: box) { [weak self] level in
            Task { @MainActor in
                guard let self, self.isRecording else { return }
                self.micLevel = level
            }
        }
        Task { await LocalTranscriptionService.shared.prepare(path: path) }
        startPartialLoop(session: sessionID)
        do {
            audioEngine.prepare()
            try audioEngine.start()
            isRecording = true
            muteSystemAudioIfNeeded()
            if pendingReleaseStop {
                pendingReleaseStop = false
                _stop()
                return
            }
        } catch {
            errorMessage = LF("Не удалось запустить микрофон: %@", error.localizedDescription)
            _cleanup()
        }
    }

    /// GigaAM не умеет стриминг, поэтому раз в ~1.2 с прогоняем накопленный
    /// PCM целиком: пользователь видит текст на вкладке «Диктовка» ещё
    /// во время речи, а на остановке приходит финальный результат.
    private func startPartialLoop(session: Int) {
        partialTask?.cancel()
        partialTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_200_000_000)
                guard let self, !Task.isCancelled,
                      self.isRecording, session == self.sessionID,
                      let box = self.localBox, let path = self.localModelPath else { break }
                guard !self.partialInFlight else { continue }
                let pcm = box.snapshot16k()
                guard pcm.count >= 8000 else { continue } // меньше 0.5 с — рано
                self.partialInFlight = true
                do {
                    let raw = try await LocalTranscriptionService.shared.transcribe(
                        pcm: pcm, vocabulary: self.glossary.contextualStrings, path: path)
                    self.partialInFlight = false
                    guard self.isRecording, session == self.sessionID else { continue }
                    let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !text.isEmpty { self.editableText = text }
                } catch {
                    self.partialInFlight = false
                }
            }
        }
    }

    private func stopPartialLoop() {
        partialTask?.cancel()
        partialTask = nil
        partialInFlight = false
    }

    /// Tap для локальной модели: копирует буферы в AudioPCMBox.
    private nonisolated static func installLocalTap(on input: AVAudioInputNode,
                                                    box: AudioPCMBox,
                                                    onLevel: @escaping @Sendable (Float) -> Void) {
        let format = input.outputFormat(forBus: 0)
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            box.append(buffer)
            if let channelData = buffer.floatChannelData?[0] {
                let count = Int(buffer.frameLength)
                var sum: Float = 0
                for i in 0..<count { sum += channelData[i] * channelData[i] }
                onLevel(sqrtf(sum / Float(max(1, count))))
            }
        }
    }

    private func startRecognitionChunk(session: Int) {
        guard let recognizer = activeRecognizer, let box = requestBox else { return }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        // Подсказываем языковой модели слова из словаря («Грок», «XAUUSD»),
        // чтобы «грок бот» не слипался в «гроб» ещё на этапе распознавания.
        request.contextualStrings = glossary.contextualStrings
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }
        recognitionRequest = request
        box.set(request)
        chunkID += 1
        let chunk = chunkID
        recognitionTask = Self.makeRecognitionTask(
            recognizer: recognizer,
            request: request,
            onText: { [weak self] segments, isFinal in
                Task { @MainActor in
                    guard let self,
                          session == self.sessionID,
                          chunk == self.chunkID,
                          self.isRecording else { return }
                    self.handleRecognition(segments: segments,
                                           isFinal: isFinal,
                                           session: session)
                }
            },
            onError: { [weak self] message in
                Task { @MainActor in
                    guard let self,
                          session == self.sessionID,
                          chunk == self.chunkID,
                          self.isRecording else { return }
                    self.errorMessage = message
                    self._cleanup()
                }
            }
        )
    }

    private func handleRecognition(segments: [GlossaryStore.Segment],
                                   isFinal: Bool,
                                   session: Int) {
        guard isRecording else { return }
        if segments.isEmpty {
            if isFinal { startRecognitionChunk(session: session) }
            return
        }
        let lastEnd = segments.last.map { $0.start + $0.duration } ?? 0
        // Если Speech сбросил таймкоды (пауза / новый chunk), сохраняем
        // уже распознанное и начинаем новый фрагмент, а не затираем его.
        if hasCurrentChunk && (lastEnd + 0.25 < lastChunkEnd || lastEnd < lastChunkEnd * 0.75) {
            commitCurrentChunk()
        }
        currentChunkText = glossary.processSegments(segments)
        lastChunkEnd = lastEnd
        hasCurrentChunk = true
        editableText = joinText(committedText, currentChunkText)
        if isFinal {
            commitCurrentChunk()
            // Пауза не должна заканчивать запись: продолжаем слушать
            // микрофон в том же сеансе, новый chunk добавится к старому.
            startRecognitionChunk(session: session)
        }
    }

    private func commitCurrentChunk() {
        guard hasCurrentChunk else { return }
        if !currentChunkText.isEmpty {
            committedText = joinText(committedText, currentChunkText)
        }
        currentChunkText = ""
        hasCurrentChunk = false
        lastChunkEnd = 0
        editableText = committedText
    }

    private func joinText(_ first: String, _ second: String) -> String {
        let a = first.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = second.trimmingCharacters(in: .whitespacesAndNewlines)
        if a.isEmpty { return b }
        if b.isEmpty { return a }
        if a.hasSuffix("\n") { return a + b }
        return a + " " + b
    }

    private func _stop() {
        guard isRecording else { return }
        if localBox != nil {
            stopLocal()
            return
        }
        commitCurrentChunk()
        stopReleaseWatcher()
        holdKeyCode = nil
        holdStartedAt = nil
        pendingReleaseStop = false
        // Плашка уходит сама при конце диктовки.
        onStop?()
        // Сразу роняем токен: поздние колбэки Speech (в т.ч. ошибка после
        // cancel()) не должны трогать уже финальный текст и не должны
        // показывать «Ошибка распознавания» после успешной диктовки.
        sessionID += 1
        isRecording = false
        let duration = startedAt.map { Date().timeIntervalSince($0) } ?? 0
        // Финальный текст — с брендами, пунктуацией и регистром под место вставки.
        let processed = glossary.process(editableText)
        let context = fieldContext
        fieldContext = nil
        _cleanup()
        deliver(processed: processed, duration: duration, context: context)
        // Плашка могла остаться при ошибке/пустом тексте — страхуемся.
        if processed.isEmpty {
            onStop?()
        }
    }

    /// Останавливает запись под локальную модель и запускает распознавание
    /// накопленного PCM; плашка скрывается после вставки результата.
    private func stopLocal() {
        stopReleaseWatcher()
        holdKeyCode = nil
        holdStartedAt = nil
        pendingReleaseStop = false
        stopPartialLoop()
        sessionID += 1
        let session = sessionID
        isRecording = false
        let duration = startedAt.map { Date().timeIntervalSince($0) } ?? 0
        let box = localBox
        localBox = nil
        let path = localModelPath
        localModelPath = nil
        let context = fieldContext
        fieldContext = nil
        _cleanup()
        guard let pcm = box?.resampled16k(), !pcm.isEmpty, let path else {
            onStop?()
            return
        }
        pendingLocalTranscription = true
        let vocabulary = glossary.contextualStrings
        Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.pendingLocalTranscription = false }
            do {
                let raw = try await LocalTranscriptionService.shared.transcribe(
                    pcm: pcm, vocabulary: vocabulary, path: path)
                guard session == self.sessionID else { return }
                let processed = self.glossary.process(raw)
                if processed.isEmpty { self.editableText = "" }
                self.deliver(processed: processed, duration: duration, context: context)
                self.onStop?()
            } catch {
                guard session == self.sessionID else { return }
                self.errorMessage = LF("Локальная модель: %@", error.localizedDescription)
                self.onStop?()
            }
        }
    }

    /// Общий финал диктовки: бренды, регистр под место вставки, история,
    /// буфер и (если включено) вставка в активное поле.
    private func deliver(processed: String, duration: TimeInterval,
                         context: ActiveFieldService.Context?) {
        let adjusted = ActiveFieldService.adjustedCapitalization(
            processed,
            context: context,
            brands: glossary.replacements.map(\.written))
        if !adjusted.isEmpty { editableText = adjusted }
        // Текст всегда уходит в буфер; вставка в поле — если включена и есть
        // разрешение Accessibility (без него синтез ⌘V блокируется macOS).
        guard !adjusted.isEmpty else { return }
        history.add(text: adjusted, duration: duration)
        copyToClipboard()
        if settings.autoPasteOnStop {
            pasteIntoActiveField(context: context)
        }
    }

    private func _cleanup() {
        SystemAudioMuter.shared.unmute()
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        requestBox?.set(nil)
        requestBox = nil
        stopPartialLoop()
        localBox = nil
        localModelPath = nil
        activeRecognizer = nil
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        recognitionRequest = nil
        recognitionTask = nil
        hasCurrentChunk = false
        currentChunkText = ""
        lastChunkEnd = 0
        isRecording = false
        micLevel = 0
        startedAt = nil
    }

    /// Вставляет распознанный текст в активное поле: сначала напрямую
    /// через Accessibility API, затем ⌘V через буфер как fallback.
    func pasteIntoActiveField(context: ActiveFieldService.Context? = nil) {
        PasteHelper.paste(editableText, restoreClipboard: true, context: context)
    }

    /// Копирует текст в буфер и вставляет в активное поле.
    func copyAndPaste() {
        copyToClipboard()
        pasteIntoActiveField()
    }

    func copyToClipboard() {
        PasteHelper.copy(editableText)
    }

}
