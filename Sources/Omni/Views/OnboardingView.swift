import SwiftUI
import AppKit
import Speech
import AVFoundation
import ApplicationServices

@MainActor
final class OnboardingState: ObservableObject {
    static let shared = OnboardingState()

    @Published var isPresented = false
    /// Устанавливается в OmniApp: показывает единственное окно мастера.
    var onPresent: (() -> Void)?
    private let key = "omni.onboarding.v1"

    private init() {
        LegacyMigration.runIfNeeded()
        if !UserDefaults.standard.bool(forKey: key) {
            isPresented = true
        }
    }

    func present() {
        isPresented = true
        onPresent?()
    }

    func complete() {
        UserDefaults.standard.set(true, forKey: key)
        isPresented = false
    }

    func reset() {
        UserDefaults.standard.removeObject(forKey: key)
        present()
    }
}

struct OnboardingView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var dictation: DictationEngine
    @ObservedObject var screenshots: ScreenshotService
    let onDone: () -> Void

    @ObservedObject private var models = ModelManager.shared
    @ObservedObject private var l10n = L10n.shared
    @State private var step = 0
    @State private var showAllModels = false
    @State private var speechStatus: SFSpeechRecognizerAuthorizationStatus = SFSpeechRecognizer.authorizationStatus()
    @State private var micGranted = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    @State private var screenGranted = ScreenRecordingPermission.isGranted
    @State private var accessibilityGranted = AXIsProcessTrusted()
    @State private var testStarted = false
    @State private var heroPulse = false

    private var steps: [String] {
        [L("Старт"), L("Доступ"), L("Модель"), L("Клавиши"), L("Проверка"), L("Готово")]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, title in
                    HStack(spacing: 5) {
                        Circle()
                            .fill(index <= step ? Design.accent : Design.raised2)
                            .frame(width: 7, height: 7)
                        Text(title)
                            .font(.system(size: 11, weight: index == step ? .semibold : .regular))
                            .foregroundStyle(index == step ? Design.textPrimary : Design.textFaint)
                            .lineLimit(1)
                            .fixedSize()
                    }
                    if index != steps.count - 1 {
                        Rectangle().fill(Design.hairline).frame(width: 12, height: 1)
                    }
                }
                Spacer(minLength: 6)
                Button(L("Пропустить")) { onDone() }
                    .buttonStyle(Design.GhostButtonStyle())
                    .fixedSize()
            }
            .padding(.horizontal, 24)
            .padding(.top, 18)
            .padding(.bottom, 10)

            Rectangle().fill(Design.hairline).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    switch step {
                    case 0: welcomeStep
                    case 1: permissionsStep
                    case 2: modelStep
                    case 3: settingsStep
                    case 4: testStep
                    default: doneStep
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Rectangle().fill(Design.hairline).frame(height: 1)

            HStack(spacing: 10) {
                // Переключатель языка — в левом нижнем углу окна.
                Picker("", selection: $l10n.language) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.displayName).tag(lang)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 160)
                .fixedSize()
                if step > 0 {
                    Button(L("Назад")) { step -= 1 }
                        .buttonStyle(Design.SecondaryButtonStyle())
                }
                if step == 2, isAnyModelDownloading {
                    Text(L("Модель скачивается в фоне — можно продолжить настройку."))
                        .font(.system(size: 11))
                        .foregroundStyle(Design.textFaint)
                }
                Spacer()
                switch step {
                case 0:
                    Button(L("Настроить разрешения")) { step = 1 }
                        .buttonStyle(Design.PrimaryButtonStyle())
                case 1:
                    Button(L("К выбору модели")) {
                        refreshPermissions()
                        step = 2
                    }
                    .buttonStyle(Design.PrimaryButtonStyle())
                case 2:
                    Button(L("К настройкам")) { step = 3 }
                        .buttonStyle(Design.PrimaryButtonStyle())
                case 3:
                    Button(L("К проверке диктовки")) { step = 4 }
                        .buttonStyle(Design.PrimaryButtonStyle())
                case 4:
                    Button(L("Продолжить")) { step = 5 }
                        .buttonStyle(Design.PrimaryButtonStyle())
                default:
                    Button(L("Готово")) { onDone() }
                        .buttonStyle(Design.PrimaryButtonStyle())
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
        }
        .frame(width: 660, height: 620)
        .background(Design.backgroundGradient)
        .onAppear { refreshPermissions() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshPermissions()
        }
    }

    private var welcomeStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Design.brandMark(size: 56)
            Text("Omni")
                .font(.system(size: 38, weight: .light))
                .foregroundStyle(Design.textPrimary)
            Text(L("Голос, буфер и скриншоты — в одном месте."))
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Design.textPrimary)
            Text(LF("Omni живёт в строке меню и работает из любого приложения: нажмите %@ для диктовки, снимите скриншот и разметьте его, а история буфера всегда под рукой.",
                    settings.binding(for: .dictation)?.display ?? "⌥Space"))
                .font(.system(size: 14))
                .foregroundStyle(Design.textMuted)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 12) {
                featureRow(L("Диктовка в активное поле"), L("Распознавание на устройстве, словарь брендов, авто-пунктуация"))
                featureRow(L("История буфера"), L("Быстрый пикер по горячей клавише и поиск"))
                featureRow(L("Скриншот и редактор"), L("Разметка, блюр, OCR и закрепление поверх окон"))
                featureRow(L("Командная палитра"), L("Все действия и поиск по истории в одном окне"))
            }
            .padding(18)
            .background(RoundedRectangle(cornerRadius: 18).fill(Design.panel))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Design.hairline, lineWidth: 0.75))

            Text(L("Дальше — разрешения, горячие клавиши и папка для скриншотов."))
                .font(.system(size: 12))
                .foregroundStyle(Design.textFaint)
        }
    }

    private var permissionsStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("Разрешения"))
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(Design.textPrimary)
            Text(L("macOS выдаёт доступы по одному. Можно настроить сейчас или вернуться позже."))
                .font(.system(size: 13))
                .foregroundStyle(Design.textMuted)

            permissionRow(title: L("Распознавание речи"),
                          subtitle: L("Нужно, чтобы превращать голос в текст"),
                          granted: speechStatus == .authorized,
                          actionTitle: speechStatus == .authorized ? L("Готово") : L("Разрешить")) {
                Task { await dictation.requestPermissions(); refreshPermissions() }
            }
            permissionRow(title: L("Микрофон"),
                          subtitle: L("Запись голоса для диктовки"),
                          granted: micGranted,
                          actionTitle: micGranted ? L("Готово") : L("Разрешить")) {
                Task { _ = await AVCaptureDevice.requestAccess(for: .audio); refreshPermissions() }
            }
            permissionRow(title: L("Запись экрана"),
                          subtitle: L("Скриншоты области и всего экрана"),
                          granted: screenGranted,
                          actionTitle: screenGranted ? L("Готово") : L("Разрешить")) {
                _ = ScreenRecordingPermission.request()
                ScreenRecordingPermission.openSettings()
                refreshPermissions()
            }
            permissionRow(title: L("Универсальный доступ"),
                          subtitle: L("Автовставка надиктованного текста в активное поле"),
                          granted: accessibilityGranted,
                          actionTitle: accessibilityGranted ? L("Готово") : L("Разрешить")) {
                ActiveFieldService.requestAccessibilityPrompt()
                ActiveFieldService.openAccessibilitySettings()
                refreshPermissions()
            }
            if !screenGranted {
                Text(L("После выдачи разрешения на запись экрана macOS может попросить перезапустить Omni."))
                    .font(.system(size: 11))
                    .foregroundStyle(Design.textFaint)
            }
        }
    }

    // MARK: - Модель

    private var isAnyModelDownloading: Bool {
        ModelCatalog.all.contains { model in
            if case .downloading = models.state(for: model) { return true }
            if case .verifying = models.state(for: model) { return true }
            return false
        }
    }

    private var modelStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("Модель диктовки"))
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(Design.textPrimary)
            Text(L("Выберите, чем распознавать речь. Модель один раз скачается внутрь Omni и будет работать офлайн. Позже её можно сменить в настройках."))
                .font(.system(size: 13))
                .foregroundStyle(Design.textMuted)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 10) {
                ForEach(ModelCatalog.featured) { model in
                    modelCard(model, featured: true)
                }
            }

            Button {
                showAllModels.toggle()
            } label: {
                HStack(spacing: 6) {
                    Text(showAllModels
                         ? L("Скрыть остальные")
                         : LF("Показать все модели (%d)", ModelCatalog.all.count))
                    Image(systemName: showAllModels ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                }
            }
            .buttonStyle(Design.GhostButtonStyle())

            if showAllModels {
                VStack(spacing: 10) {
                    ForEach(ModelCatalog.extras) { model in
                        modelCard(model, featured: false)
                    }
                }
            }

            Text(L("Если пропустить выбор, диктовка останется на системном распознавании Apple."))
                .font(.system(size: 11))
                .foregroundStyle(Design.textFaint)
        }
    }

    private func modelCard(_ model: LocalModel, featured: Bool) -> some View {
        let state = models.state(for: model)
        let selected = settings.selectedModelID == model.id
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Circle()
                    .fill(selected ? Design.accent : Design.raised2)
                    .frame(width: 8, height: 8)
                if !model.roleTitle.isEmpty {
                    Text(model.roleTitle.uppercased())
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Design.textMuted)
                }
                Text(model.name)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Design.textPrimary)
                Spacer(minLength: 8)
                Text(model.sizeText)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Design.textMuted)
            }

            Text(model.description)
                .font(.system(size: 12))
                .foregroundStyle(Design.textMuted)
                .fixedSize(horizontal: false, vertical: true)

            if featured {
                HStack(spacing: 10) {
                    ForEach(model.languages, id: \.self) { lang in
                        if let grade = model.grade(for: lang) {
                            gradeChip(lang: lang, grade: grade, wer: model.werText(for: lang))
                        }
                    }
                    if let punct = model.punctText {
                        Text(LF("Пунктуация %@", punct))
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(Design.textFaint)
                    }
                }
                HStack(spacing: 6) {
                    ForEach(model.tags, id: \.self) { tag in
                        Text(tag)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Design.textMuted)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Design.raised))
                    }
                    Spacer(minLength: 0)
                    Text(model.license)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(Design.textFaint)
                }
            }

            modelStateRow(model, state: state)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14).fill(Design.panel))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(selected ? Design.hairlineStrong : Design.hairline, lineWidth: 0.75))
    }

    private func gradeChip(lang: String, grade: String, wer: String?) -> some View {
        HStack(spacing: 4) {
            Text(grade)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Design.signalInk)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 4).fill(Design.accent))
            Text(lang.uppercased() + (wer.map { " \($0)" } ?? ""))
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(Design.textMuted)
        }
    }

    @ViewBuilder
    private func modelStateRow(_ model: LocalModel, state: ModelState) -> some View {
        switch state {
        case .idle:
            HStack {
                Spacer()
                Button(LF("Скачать %@", model.sizeText)) {
                    settings.selectedModelID = model.id
                    models.download(model)
                }
                .buttonStyle(Design.SecondaryButtonStyle())
            }
        case .downloading(let progress):
            VStack(alignment: .leading, spacing: 5) {
                ProgressView(value: progress.fraction)
                    .progressViewStyle(.linear)
                    .tint(Design.accent)
                HStack {
                    Text(progressText(progress))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Design.textMuted)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Button(L("Отмена")) { models.cancel(model) }
                        .buttonStyle(Design.GhostButtonStyle())
                }
            }
        case .verifying:
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text(L("Проверяем файл…"))
                    .font(.system(size: 11))
                    .foregroundStyle(Design.textMuted)
                Spacer()
            }
        case .installed:
            HStack(spacing: 8) {
                Label(L("Установлена"), systemImage: "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Design.textPrimary)
                Spacer()
                if settings.selectedModelID == model.id {
                    Text(L("Выбрана"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Design.textFaint)
                } else {
                    Button(L("Выбрать")) { settings.selectedModelID = model.id }
                        .buttonStyle(Design.SecondaryButtonStyle())
                }
            }
        case .failed(let message):
            VStack(alignment: .leading, spacing: 6) {
                Text(message)
                    .font(.system(size: 11))
                    .foregroundStyle(Design.amber)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Spacer()
                    Button(L("Повторить")) {
                        settings.selectedModelID = model.id
                        models.download(model)
                    }
                    .buttonStyle(Design.SecondaryButtonStyle())
                }
            }
        }
    }

    private func progressText(_ progress: ModelDownloadProgress) -> String {
        let percent = Int((progress.fraction * 100).rounded())
        let received = LocalModel.formatBytes(progress.receivedBytes)
        let total = LocalModel.formatBytes(progress.totalBytes)
        var text = LF("%d%% · %@ из %@", percent, received, total)
        if progress.bytesPerSecond > 1 {
            text += " · " + LocalModel.formatBytes(Int64(progress.bytesPerSecond)) + L("/с")
        }
        if let eta = progress.etaSeconds {
            text += LF(" · осталось %d:%02d", Int(eta) / 60, Int(eta) % 60)
        }
        return text
    }

    private var settingsStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("Настройки"))
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(Design.textPrimary)
            Text(L("Назначьте горячие клавиши и выберите папку для сохранения скриншотов. Всё это можно изменить позже в настройках."))
                .font(.system(size: 13))
                .foregroundStyle(Design.textMuted)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 0) {
                ForEach(HotKeyAction.allCases) { action in
                    if let binding = settings.binding(for: action) {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(action.title)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(Design.textPrimary)
                                Text(shortcutActionHint(action))
                                    .font(.system(size: 11))
                                    .foregroundStyle(Design.textFaint)
                            }
                            Spacer(minLength: 8)
                            HotKeyRecorderButton(binding: binding) { newBinding in
                                settings.setBinding(newBinding)
                            }
                        }
                        .padding(.vertical, 5)
                        if action != HotKeyAction.allCases.last {
                            Rectangle().fill(Design.hairline).frame(height: 1)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 16).fill(Design.panel))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Design.hairline, lineWidth: 0.75))

            if hasConflicts {
                Design.banner(L("Одинаковые комбинации у нескольких действий — сработает только первое."),
                              icon: "exclamationmark.triangle.fill",
                              tint: Design.amber)
            }

            if settings.bindings.contains(where: { $0.isModifierOnly }), !AXIsProcessTrusted() {
                Design.banner(L("Одиночная клавиша (⌘/⌥/⌃/⇧/fn) работает глобально только с разрешением «Универсальный доступ» — включите его в разделе «Доступ»."),
                              icon: "exclamationmark.triangle.fill",
                              tint: Design.amber)
            }

            VStack(alignment: .leading, spacing: 10) {
                Text(L("Сохранение скриншотов"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Design.textMuted)
                ScreenshotSaveLocationRow(settings: settings)
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 14).fill(Design.panel))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Design.hairline, lineWidth: 0.75))
        }
    }

    private var hasConflicts: Bool {
        let combos = settings.bindings.map { "\($0.keyCode)-\($0.modifiers)" }
        return Set(combos).count != combos.count
    }

    private func shortcutActionHint(_ action: HotKeyAction) -> String {
        switch action {
        case .dictation: return L("Вкл/выкл запись по нажатию")
        case .screenshotRegionClipboard: return L("Выделить область и сразу скопировать")
        case .screenshotRegionEditor: return L("Выделить область и открыть редактор")
        case .screenshotFullClipboard: return L("Снять весь экран и сразу скопировать")
        case .screenshotFullEditor: return L("Снять весь экран и открыть редактор")
        case .clipboard: return L("Открыть историю буфера")
        case .palette: return L("Поиск действий, буфера и истории")
        }
    }

    private var testStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("Проверка диктовки"))
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(Design.textPrimary)
            Text(L("Нажмите кнопку, скажите пару фраз и остановите запись. Текст появится ниже."))
                .font(.system(size: 13))
                .foregroundStyle(Design.textMuted)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                Button {
                    if dictation.isRecording {
                        dictation.handleHotKeyPress()
                    } else {
                        testStarted = true
                        DictationOverlayController.shared.show(engine: dictation)
                        dictation.handleHotKeyPress()
                    }
                } label: {
                    Label(dictation.isRecording ? L("Остановить") : L("Начать тест"),
                          systemImage: dictation.isRecording ? "stop.fill" : "mic.fill")
                }
                .buttonStyle(Design.PrimaryButtonStyle())
                if let binding = settings.binding(for: .dictation) {
                    Design.kbd(binding.display)
                    Text(L("или горячая клавиша"))
                        .font(.system(size: 11))
                        .foregroundStyle(Design.textFaint)
                }
                Spacer()
                if dictation.isRecording {
                    Text(L("Слушаю…"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Design.textMuted)
                }
            }

            StudioTextArea(
                text: $dictation.editableText,
                placeholder: testStarted ? L("Говорите — здесь появится текст…") : L("Нажмите «Начать тест»"),
                minHeight: 150)
                .padding(6)
                .background(RoundedRectangle(cornerRadius: 14).fill(Design.panel))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Design.hairline, lineWidth: 0.75))

            if let error = dictation.errorMessage {
                Design.banner(error, tint: Design.danger)
            }
            if !dictation.editableText.isEmpty {
                Design.banner(LF("Распознано %d символов.", dictation.editableText.count), icon: "checkmark.circle.fill", tint: Design.soft)
            }
        }
    }

    private var doneStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Design.brandMark(size: 52)
            Text(L("Всё готово"))
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(Design.textPrimary)
            Text(L("Omni останется в строке меню. Закрытие главного окна не завершает приложение — вернуться можно по иконке в меню-баре."))
                .font(.system(size: 14))
                .foregroundStyle(Design.textMuted)
                .fixedSize(horizontal: false, vertical: true)

            doneHero

            Text(L("Горячие клавиши и папку скриншотов можно изменить в любой момент в настройках."))
                .font(.system(size: 12))
                .foregroundStyle(Design.textFaint)
        }
    }

    private var doneHero: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 22)
                .fill(Design.panel)
            RadialGradient(
                colors: [Color.white.opacity(0.10), Color.clear],
                center: .center,
                startRadius: 10,
                endRadius: 220)
            Canvas { context, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let points = [
                    CGPoint(x: size.width / 2 - 150, y: size.height / 2 - 48),
                    CGPoint(x: size.width / 2 + 150, y: size.height / 2 - 48),
                    CGPoint(x: size.width / 2, y: size.height / 2 + 82),
                ]
                for point in points {
                    var path = Path()
                    path.move(to: center)
                    path.addLine(to: point)
                    context.stroke(path, with: .color(Color.white.opacity(0.10)), lineWidth: 1)
                }
            }
            Circle()
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
                .frame(width: 170, height: 170)
                .scaleEffect(heroPulse ? 1.06 : 0.96)
            Circle()
                .stroke(Color.white.opacity(0.05), lineWidth: 1)
                .frame(width: 250, height: 250)
                .scaleEffect(heroPulse ? 0.98 : 1.04)
            VStack(spacing: 8) {
                Design.brandMark(size: 64)
                Text("Omni")
                    .font(.system(size: 20, weight: .light))
                    .foregroundStyle(Design.textPrimary)
            }
            doneBadge("mic.fill", L("Диктовка"))
                .offset(x: -150, y: -48)
            doneBadge("doc.on.doc", L("Буфер"))
                .offset(x: 150, y: -48)
            doneBadge("viewfinder", L("Скриншот"))
                .offset(x: 0, y: 82)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 230)
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Design.hairline, lineWidth: 0.75))
        .onAppear {
            withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) {
                heroPulse = true
            }
        }
    }

    private func doneBadge(_ icon: String, _ title: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
            Text(title)
                .font(.system(size: 11, weight: .medium))
        }
        .foregroundStyle(Design.textPrimary)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Capsule().fill(Design.raised.opacity(0.9)))
        .overlay(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 0.75))
    }

    private func featureRow(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Design.textPrimary)
            Text(subtitle)
                .font(.system(size: 11))
                .foregroundStyle(Design.textMuted)
        }
    }

    private func permissionRow(title: String, subtitle: String,
                               granted: Bool, actionTitle: String,
                               action: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Circle()
                .fill(granted ? Design.accent : Design.raised2)
                .frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Design.textPrimary)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(Design.textMuted)
            }
            Spacer(minLength: 8)
            if granted {
                Text(L("Готово"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Design.textFaint)
            } else {
                Button(actionTitle, action: action)
                    .buttonStyle(Design.SecondaryButtonStyle())
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14).fill(Design.panel))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Design.hairline, lineWidth: 0.75))
    }

    private func refreshPermissions() {
        speechStatus = SFSpeechRecognizer.authorizationStatus()
        micGranted = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        screenGranted = ScreenRecordingPermission.isGranted
        accessibilityGranted = AXIsProcessTrusted()
    }
}
