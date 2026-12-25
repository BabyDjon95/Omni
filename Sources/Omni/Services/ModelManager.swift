import Foundation
import CryptoKit

struct ModelDownloadProgress: Equatable {
    var receivedBytes: Int64
    var totalBytes: Int64
    var bytesPerSecond: Double

    var fraction: Double {
        guard totalBytes > 0 else { return 0 }
        return min(1, max(0, Double(receivedBytes) / Double(totalBytes)))
    }

    var etaSeconds: Double? {
        guard bytesPerSecond > 1, totalBytes > receivedBytes else { return nil }
        return Double(totalBytes - receivedBytes) / bytesPerSecond
    }
}

enum ModelState: Equatable {
    case idle
    case downloading(ModelDownloadProgress)
    case verifying
    case installed
    case failed(String)
}

/// Скачивает и хранит локальные модели диктовки:
/// `~/Library/Application Support/Omni/Models/<id>/<file>`.
/// Проверяет SHA-256, умеет докачивать после обрыва и пробует зеркало при ошибке.
@MainActor
final class ModelManager: NSObject, ObservableObject {
    static let shared = ModelManager()

    @Published private(set) var states: [String: ModelState] = [:]

    private var session: URLSession!
    private var tasks: [String: URLSessionDownloadTask] = [:]
    private var resumeData: [String: Data] = [:]
    private var cancelled: Set<String> = []
    private var triedFallback: Set<String> = []
    private var lastSample: [String: (date: Date, bytes: Int64)] = [:]
    private var speedCache: [String: Double] = [:]

    private override init() {
        super.init()
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 60 * 60 * 6
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        session = URLSession(configuration: config, delegate: self, delegateQueue: queue)
        refreshInstalled()
    }

    // MARK: - Paths

    static var modelsDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("Omni/Models", isDirectory: true)
    }

    func directory(for model: LocalModel) -> URL {
        Self.modelsDirectory.appendingPathComponent(model.id, isDirectory: true)
    }

    func fileURL(for model: LocalModel) -> URL {
        directory(for: model).appendingPathComponent(model.fileName)
    }

    func state(for model: LocalModel) -> ModelState {
        states[model.id] ?? .idle
    }

    func isInstalled(_ model: LocalModel) -> Bool {
        if case .installed = state(for: model) { return true }
        return false
    }

    /// Путь к файлу выбранной в настройках модели, если он уже скачан.
    func installedSelectedModelPath(settings: AppSettings) -> String? {
        guard let model = ModelCatalog.model(id: settings.selectedModelID) else { return nil }
        let url = fileURL(for: model)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url.path
    }

    // MARK: - State

    /// Сверяет файлы на диске с каталогом при запуске.
    func refreshInstalled() {
        for model in ModelCatalog.all {
            let current = states[model.id]
            if case .downloading = current { continue }
            if case .verifying = current { continue }
            let url = fileURL(for: model)
            if let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
               let size = attrs[.size] as? Int64,
               size == model.sizeBytes {
                states[model.id] = .installed
            } else {
                states[model.id] = .idle
            }
        }
    }

    // MARK: - Download

    func download(_ model: LocalModel) {
        switch state(for: model) {
        case .downloading, .verifying, .installed:
            return
        case .idle, .failed:
            break
        }

        let available = Self.availableDiskSpace()
        let needed = model.sizeBytes + 100 * 1024 * 1024
        if available > 0, available < needed {
            states[model.id] = .failed(
                LF("Недостаточно места на диске: нужно %@.", LocalModel.formatBytes(needed)))
            return
        }

        states[model.id] = .downloading(
            ModelDownloadProgress(receivedBytes: 0, totalBytes: model.sizeBytes, bytesPerSecond: 0))
        lastSample.removeValue(forKey: model.id)
        speedCache.removeValue(forKey: model.id)
        cancelled.remove(model.id)
        startTask(for: model, useFallback: false)
    }

    func cancel(_ model: LocalModel) {
        cancelled.insert(model.id)
        tasks[model.id]?.cancel(byProducingResumeData: { [weak self] data in
            guard let data else { return }
            Task { @MainActor in self?.resumeData[model.id] = data }
        })
    }

    func delete(_ model: LocalModel) {
        cancel(model)
        try? FileManager.default.removeItem(at: directory(for: model))
        states[model.id] = .idle
    }

    private func startTask(for model: LocalModel, useFallback: Bool) {
        let task: URLSessionDownloadTask
        if !useFallback, let data = resumeData[model.id] {
            resumeData.removeValue(forKey: model.id)
            task = session.downloadTask(withResumeData: data)
        } else {
            let url = useFallback ? (model.fallbackURL ?? model.url) : model.url
            task = session.downloadTask(with: url)
        }
        task.taskDescription = model.id
        tasks[model.id] = task
        task.resume()
    }

    private func updateProgress(id: String, written: Int64, expected: Int64) {
        let now = Date()
        var speed = speedCache[id] ?? 0
        if let last = lastSample[id] {
            let dt = now.timeIntervalSince(last.date)
            if dt > 0.25 {
                let instant = Double(max(0, written - last.bytes)) / dt
                speed = speed * 0.7 + instant * 0.3
                speedCache[id] = speed
                lastSample[id] = (now, written)
            }
        } else {
            lastSample[id] = (now, written)
        }
        let total = expected > 0 ? expected : (ModelCatalog.model(id: id)?.sizeBytes ?? 0)
        states[id] = .downloading(
            ModelDownloadProgress(receivedBytes: written, totalBytes: total, bytesPerSecond: speed))
    }

    private func finishDownload(id: String, fileURL: URL) async {
        tasks.removeValue(forKey: id)
        guard let model = ModelCatalog.model(id: id) else {
            try? FileManager.default.removeItem(at: fileURL)
            return
        }
        states[id] = .verifying
        let digest = await Task.detached(priority: .utility) { Self.sha256(of: fileURL) }.value
        guard digest?.lowercased() == model.sha256.lowercased() else {
            try? FileManager.default.removeItem(at: fileURL)
            states[id] = .failed(L("Файл модели повреждён. Проверьте соединение и попробуйте ещё раз."))
            return
        }
        do {
            let dir = directory(for: model)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let destination = dir.appendingPathComponent(model.fileName)
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            try FileManager.default.moveItem(at: fileURL, to: destination)
            states[id] = .installed
        } catch {
            try? FileManager.default.removeItem(at: fileURL)
            states[id] = .failed(LF("Не удалось установить модель: %@", error.localizedDescription))
        }
    }

    private func handleFailure(id: String, error: Error, resume: Data?) {
        tasks.removeValue(forKey: id)
        if cancelled.remove(id) != nil {
            if let resume { resumeData[id] = resume }
            states[id] = .idle
            return
        }
        if let model = ModelCatalog.model(id: id),
           let fallback = model.fallbackURL,
           !triedFallback.contains(id) {
            // Основной источник не ответил — пробуем зеркало.
            triedFallback.insert(id)
            resumeData.removeValue(forKey: id)
            states[id] = .downloading(
                ModelDownloadProgress(receivedBytes: 0, totalBytes: model.sizeBytes, bytesPerSecond: 0))
            lastSample.removeValue(forKey: id)
            speedCache.removeValue(forKey: id)
            let task = session.downloadTask(with: fallback)
            task.taskDescription = id
            tasks[id] = task
            task.resume()
            return
        }
        if let resume { resumeData[id] = resume }
        states[id] = .failed(LF("Не удалось скачать: %@", error.localizedDescription))
    }

    // MARK: - Helpers

    private static func availableDiskSpace() -> Int64 {
        let url = URL(fileURLWithPath: NSHomeDirectory())
        if let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
           let capacity = values.volumeAvailableCapacityForImportantUsage {
            return capacity
        }
        return 0
    }

    nonisolated static func sha256(of url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            guard let chunk = try? handle.read(upToCount: 1024 * 1024), !chunk.isEmpty else {
                break
            }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

extension ModelManager: URLSessionDownloadDelegate {
    nonisolated func urlSession(_ session: URLSession,
                                downloadTask: URLSessionDownloadTask,
                                didWriteData bytesWritten: Int64,
                                totalBytesWritten: Int64,
                                totalBytesExpectedToWrite: Int64) {
        guard let id = downloadTask.taskDescription else { return }
        Task { @MainActor [weak self] in
            self?.updateProgress(id: id, written: totalBytesWritten, expected: totalBytesExpectedToWrite)
        }
    }

    nonisolated func urlSession(_ session: URLSession,
                                downloadTask: URLSessionDownloadTask,
                                didFinishDownloadingTo location: URL) {
        guard let id = downloadTask.taskDescription else { return }
        // Временный файл удаляется сразу после возврата из метода — копируем.
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("omni-model-\(id)-\(UUID().uuidString).download")
        do {
            try? FileManager.default.removeItem(at: temp)
            try FileManager.default.copyItem(at: location, to: temp)
        } catch {
            Task { @MainActor [weak self] in
                self?.states[id] = .failed(L("Не удалось сохранить файл модели."))
            }
            return
        }
        Task { @MainActor [weak self] in
            await self?.finishDownload(id: id, fileURL: temp)
        }
    }

    nonisolated func urlSession(_ session: URLSession,
                                task: URLSessionTask,
                                didCompleteWithError error: Error?) {
        guard let error, let id = task.taskDescription else { return }
        let resume = (error as NSError).userInfo[NSURLSessionDownloadTaskResumeData] as? Data
        Task { @MainActor [weak self] in
            self?.handleFailure(id: id, error: error, resume: resume)
        }
    }
}
