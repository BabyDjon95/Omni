import Foundation
import Combine

/// Запись истории диктовок: текст, время и длительность сессии.
struct DictationHistoryEntry: Identifiable, Codable, Equatable {
    var id = UUID()
    var text: String
    var date: Date
    var duration: TimeInterval

    var wordCount: Int {
        text.split(whereSeparator: { $0.isWhitespace }).count
    }
}

/// Хранилище истории диктовок (UserDefaults, до 100 записей).
@MainActor
final class DictationHistoryStore: ObservableObject {
    @Published var entries: [DictationHistoryEntry] = []

    private let storageKey = "omni.dictation.history.v1"
    private let maxEntries = 100

    init() {
        load()
    }

    func add(text: String, duration: TimeInterval) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        entries.insert(DictationHistoryEntry(text: trimmed, date: Date(), duration: duration), at: 0)
        if entries.count > maxEntries {
            entries = Array(entries.prefix(maxEntries))
        }
        save()
    }

    func delete(_ entry: DictationHistoryEntry) {
        entries.removeAll { $0.id == entry.id }
        save()
    }

    func clear() {
        entries.removeAll()
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(entries) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    private func load() {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode([DictationHistoryEntry].self, from: data) {
            entries = decoded
        }
    }
}
