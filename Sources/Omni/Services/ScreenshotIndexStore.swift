import AppKit
import Combine
import Foundation

/// Запись индекса сохранённого скриншота: файл + распознанный текст.
struct IndexedScreenshot: Codable, Identifiable, Equatable {
    let id: UUID
    let path: String
    let fileName: String
    let createdAt: Date
    var modifiedAt: Date?
    var text: String

    var url: URL { URL(fileURLWithPath: path) }
}

/// Индекс OCR-текста сохранённых скриншотов для поиска из вкладки
/// «Скриншот» и командной палитры. Хранится в Application Support.
@MainActor
final class ScreenshotIndexStore: ObservableObject {
    static let shared = ScreenshotIndexStore()

    @Published private(set) var entries: [IndexedScreenshot] = []
    @Published private(set) var isIndexing = false

    private let storageURL: URL
    private var scanTask: Task<Void, Never>?

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let dir = base.appendingPathComponent("Omni", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        storageURL = dir.appendingPathComponent("screenshot-index.json")
        load()
    }

    // MARK: - Indexing

    /// Индексирует только что сохранённый файл (из редактора).
    func index(url: URL, image: NSImage? = nil) {
        let path = url.standardizedFileURL.path
        let fileName = url.lastPathComponent
        Task { @MainActor [weak self] in
            let source = image ?? NSImage(contentsOf: url)
            guard let source else { return }
            let text = await ScreenshotService.ocrText(in: source) ?? ""
            guard let self else { return }
            let modified = Self.modificationDate(of: url)
            if let idx = self.entries.firstIndex(where: { $0.path == path }) {
                self.entries[idx].text = text
                self.entries[idx].modifiedAt = modified
            } else {
                self.entries.append(IndexedScreenshot(
                    id: UUID(),
                    path: path,
                    fileName: fileName,
                    createdAt: modified ?? Date(),
                    modifiedAt: modified,
                    text: text))
            }
            self.entries.sort { $0.createdAt > $1.createdAt }
            self.save()
        }
    }

    /// Сканирует папку сохранения и доиндексирует новые/изменённые
    /// скриншоты Omni (`screenshot-*.png`). Старые записи сохраняются.
    func scan(directory: URL) {
        scanTask?.cancel()
        let directoryPath = directory.standardizedFileURL.path
        scanTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let fm = FileManager.default
            let urls = (try? fm.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.contentModificationDateKey],
                options: [.skipsHiddenFiles])) ?? []
            let candidates = urls.filter { url in
                let name = url.lastPathComponent.lowercased()
                let ext = url.pathExtension.lowercased()
                return name.hasPrefix("screenshot-") && ["png", "jpg", "jpeg"].contains(ext)
            }
            // Убираем из индекса удалённые файлы.
            let existingPaths = Set(candidates.map { $0.standardizedFileURL.path })
            let before = self.entries.count
            self.entries.removeAll { entry in
                entry.path.hasPrefix(directoryPath) && !existingPaths.contains(entry.path)
            }
            if self.entries.count != before { self.save() }

            guard !candidates.isEmpty else { return }
            self.isIndexing = true
            defer { self.isIndexing = false }
            for url in candidates {
                if Task.isCancelled { return }
                let path = url.standardizedFileURL.path
                let modified = Self.modificationDate(of: url)
                if let idx = self.entries.firstIndex(where: { $0.path == path }),
                   !self.entries[idx].text.isEmpty,
                   self.entries[idx].modifiedAt == modified {
                    continue
                }
                guard let image = NSImage(contentsOf: url) else { continue }
                let text = await ScreenshotService.ocrText(in: image) ?? ""
                if Task.isCancelled { return }
                if let idx = self.entries.firstIndex(where: { $0.path == path }) {
                    self.entries[idx].text = text
                    self.entries[idx].modifiedAt = modified
                } else {
                    self.entries.append(IndexedScreenshot(
                        id: UUID(),
                        path: path,
                        fileName: url.lastPathComponent,
                        createdAt: modified ?? Date(),
                        modifiedAt: modified,
                        text: text))
                }
            }
            self.entries.sort { $0.createdAt > $1.createdAt }
            self.save()
        }
    }

    // MARK: - Search

    func search(_ query: String, limit: Int = 30) -> [IndexedScreenshot] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return Array(entries.prefix(limit)) }
        let tokens = q.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        let scored: [(IndexedScreenshot, Double)] = entries.compactMap { entry in
            let haystack = (entry.text + " " + entry.fileName).lowercased()
            var score = 0.0
            if haystack.contains(q) { score += 4 }
            for token in tokens where haystack.contains(token) { score += 1 }
            guard score > 0 else { return nil }
            return (entry, score)
        }
        return scored
            .sorted { a, b in
                if a.1 != b.1 { return a.1 > b.1 }
                return a.0.createdAt > b.0.createdAt
            }
            .prefix(limit)
            .map(\.0)
    }

    // MARK: - Persistence

    private static func modificationDate(of url: URL) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }

    private func load() {
        guard let data = try? Data(contentsOf: storageURL),
              let decoded = try? JSONDecoder().decode([IndexedScreenshot].self, from: data) else {
            return
        }
        entries = decoded.sorted { $0.createdAt > $1.createdAt }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        try? data.write(to: storageURL, options: .atomic)
    }
}
