import AVFoundation
import Foundation
import TranscribeCpp

/// Копит PCM с микрофонного tap'а в моно float и по запросу
/// пересэмплирует в 16 кГц mono float32 — формат transcribe.cpp.
final class AudioPCMBox: @unchecked Sendable {
    private let lock = NSLock()
    private var samples: [Float] = []
    private let sourceRate: Double

    init(sourceRate: Double) {
        self.sourceRate = sourceRate
    }

    var isEmpty: Bool {
        lock.lock()
        defer { lock.unlock() }
        return samples.isEmpty
    }

    /// Вызывается из realtime-потока tap'а: копируем сэмплы в моно.
    func append(_ buffer: AVAudioPCMBuffer) {
        let frames = Int(buffer.frameLength)
        guard frames > 0, let channels = buffer.floatChannelData else { return }
        let channelCount = Int(buffer.format.channelCount)
        var mono = [Float](repeating: 0, count: frames)
        if channelCount == 1 {
            mono.withUnsafeMutableBufferPointer { dst in
                dst.baseAddress?.update(from: channels[0], count: frames)
            }
        } else {
            for ch in 0..<channelCount {
                let src = channels[ch]
                for i in 0..<frames { mono[i] += src[i] }
            }
            let inv = 1 / Float(channelCount)
            for i in 0..<frames { mono[i] *= inv }
        }
        lock.lock()
        samples.append(contentsOf: mono)
        lock.unlock()
    }

    /// Забирает накопленное и возвращает 16 кГц mono float32.
    func resampled16k() -> [Float] {
        lock.lock()
        let raw = samples
        samples = []
        lock.unlock()
        return Self.resample(raw, from: sourceRate)
    }

    /// Копия накопленного на данный момент, 16 кГц mono float32 (для
    /// промежуточного текста во время записи). Накопленное не очищает.
    func snapshot16k() -> [Float] {
        lock.lock()
        let raw = samples
        lock.unlock()
        return Self.resample(raw, from: sourceRate)
    }

    private static func resample(_ raw: [Float], from sourceRate: Double) -> [Float] {
        guard !raw.isEmpty else { return [] }
        if abs(sourceRate - 16000) < 1 { return raw }

        guard let inFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                           sampleRate: sourceRate,
                                           channels: 1,
                                           interleaved: false),
              let outFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                            sampleRate: 16000,
                                            channels: 1,
                                            interleaved: false),
              let converter = AVAudioConverter(from: inFormat, to: outFormat),
              let inBuffer = AVAudioPCMBuffer(pcmFormat: inFormat,
                                              frameCapacity: AVAudioFrameCount(raw.count))
        else { return raw }

        inBuffer.frameLength = AVAudioFrameCount(raw.count)
        raw.withUnsafeBufferPointer { src in
            inBuffer.floatChannelData?[0].update(from: src.baseAddress!, count: raw.count)
        }

        let capacity = AVAudioFrameCount(Double(raw.count) * 16000 / sourceRate) + 1024
        guard let outBuffer = AVAudioPCMBuffer(pcmFormat: outFormat, frameCapacity: capacity) else {
            return raw
        }
        var fed = false
        var conversionError: NSError?
        let status = converter.convert(to: outBuffer, error: &conversionError) { _, outStatus in
            if fed {
                outStatus.pointee = .endOfStream
                return nil
            }
            fed = true
            outStatus.pointee = .haveData
            return inBuffer
        }
        guard status != .error, outBuffer.frameLength > 0,
              let outData = outBuffer.floatChannelData?[0] else { return raw }
        return Array(UnsafeBufferPointer(start: outData, count: Int(outBuffer.frameLength)))
    }
}

/// Загруженная модель transcribe.cpp и её сессия. Сессия не Sendable,
/// поэтому все обращения к ней сериализованы одной очередью.
final class LocalModelEngine: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.omni.local-asr", qos: .userInitiated)
    private let session: Session
    private let supportsVocabulary: Bool

    init(path: String) throws {
        let model = try Model(path: path)
        self.session = try model.session()
        self.supportsVocabulary = model.supports(.vocabulary)
    }

    /// Дожидается завершения текущего распознавания (вызывается при выходе).
    func waitUntilIdle() {
        queue.sync {}
    }

    /// Распознаёт 16 кГц mono float32 PCM. Блокирующий вызов уходит
    /// на фоновую очередь, чтобы не морозить main.
    func transcribe(pcm: [Float], vocabulary: [String], language: String?) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { [self] in
                do {
                    var options = RunOptions()
                    if supportsVocabulary, !vocabulary.isEmpty {
                        options.vocabulary = vocabulary
                    }
                    if let language { options.language = language }
                    let transcript = try session.run(pcm, options: options)
                    continuation.resume(returning: transcript.text)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}

/// Локальное распознавание речи через transcribe.cpp (GGUF + Metal).
/// Модель загружается один раз и переиспользуется между диктовками.
@MainActor
final class LocalTranscriptionService: ObservableObject {
    static let shared = LocalTranscriptionService()

    @Published private(set) var loadedPath: String?
    @Published private(set) var isLoading = false
    @Published private(set) var lastError: String?

    private var engine: LocalModelEngine?
    private var enginePath: String?
    private var loadingTask: Task<LocalModelEngine, Error>?
    private var loadingPath: String?

    private init() {}

    /// Прогревает модель в фоне (пока пользователь говорит).
    func prepare(path: String) async {
        _ = try? await loadEngine(path: path)
    }

    /// Распознаёт накопленный PCM выбранной моделью.
    func transcribe(pcm: [Float], vocabulary: [String], path: String) async throws -> String {
        let engine = try await loadEngine(path: path)
        return try await engine.transcribe(pcm: pcm, vocabulary: vocabulary, language: nil)
    }

    /// Освобождает модель перед выходом из приложения: ggml/Metal-устройство
    /// должно быть уничтожено до статических деструкторов, иначе runtime
    /// падает с GGML_ASSERT при завершении процесса.
    func shutdown() {
        loadingTask?.cancel()
        loadingTask = nil
        loadingPath = nil
        let old = engine
        engine = nil
        enginePath = nil
        loadedPath = nil
        isLoading = false
        old?.waitUntilIdle()
        withExtendedLifetime(old) {}
    }

    private func loadEngine(path: String) async throws -> LocalModelEngine {
        if let engine, enginePath == path { return engine }
        if let loadingTask, loadingPath == path { return try await loadingTask.value }
        engine = nil
        enginePath = nil
        loadingPath = path
        isLoading = true
        let task = Task.detached(priority: .userInitiated) {
            try LocalModelEngine(path: path)
        }
        loadingTask = task
        do {
            let loaded = try await task.value
            engine = loaded
            enginePath = path
            loadedPath = path
            isLoading = false
            loadingTask = nil
            loadingPath = nil
            lastError = nil
            return loaded
        } catch {
            isLoading = false
            loadingTask = nil
            loadingPath = nil
            lastError = error.localizedDescription
            throw error
        }
    }
}
