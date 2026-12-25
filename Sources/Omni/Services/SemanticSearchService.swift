import Foundation
import NaturalLanguage

/// Документ для семантического поиска: запись буфера или истории диктовок.
struct SemanticDocument: Identifiable {
    enum Source: String {
        case clipboard
        case dictation
        case screenshot
    }

    let id: String
    let text: String
    let date: Date
    let source: Source
}

struct SemanticMatch: Identifiable {
    let document: SemanticDocument
    let score: Double
    var id: String { document.id }
}

/// Поиск по буферу и истории диктовок: NLEmbedding (sentence embeddings) +
/// лексический fallback. Русский и английский текст кодируются одной
/// моделью (sentenceEmbedding(.english) возвращает векторы и для кириллицы);
/// если embedding недоступен — остаётся точный/токенный поиск.
@MainActor
final class SemanticSearchService {
    static let shared = SemanticSearchService()

    private let embedding: NLEmbedding?
    private var cache: [String: [Double]] = [:]
    private var cacheOrder: [String] = []
    private let maxCache = 600

    private init() {
        embedding = NLEmbedding.sentenceEmbedding(for: .english)
            ?? NLEmbedding.sentenceEmbedding(for: .russian)
    }

    var isSemanticAvailable: Bool { embedding != nil }

    func search(_ query: String,
                documents: [SemanticDocument],
                limit: Int = 30) -> [SemanticMatch] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return documents.prefix(limit).map { SemanticMatch(document: $0, score: 0) }
        }
        let lowerQuery = trimmed.lowercased()
        let queryTokens = Set(tokens(lowerQuery))
        let queryVector = vector(for: trimmed)

        var matches: [SemanticMatch] = []
        for document in documents {
            let lower = document.text.lowercased()
            var lexical = 0.0
            if lower.contains(lowerQuery) {
                lexical = 1.0
            } else if !queryTokens.isEmpty {
                let docTokens = Set(tokens(lower))
                let overlap = queryTokens.intersection(docTokens).count
                lexical = Double(overlap) / Double(queryTokens.count)
            }
            var semantic = 0.0
            if let queryVector, let docVector = vector(for: document.text) {
                semantic = cosine(queryVector, docVector)
            }
            let score = queryVector == nil
                ? lexical
                : (0.65 * semantic + 0.35 * lexical)
            if lexical > 0 || score > 0.22 {
                matches.append(SemanticMatch(document: document, score: score))
            }
        }
        return Array(matches.sorted { $0.score > $1.score }.prefix(limit))
    }

    private func vector(for text: String) -> [Double]? {
        let key = String(text.prefix(600))
        if let cached = cache[key] { return cached }
        guard let embedding, let vector = embedding.vector(for: key) else { return nil }
        cache[key] = vector
        cacheOrder.append(key)
        if cacheOrder.count > maxCache {
            let old = cacheOrder.removeFirst()
            cache.removeValue(forKey: old)
        }
        return vector
    }

    private func tokens(_ text: String) -> [String] {
        text.split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
            .filter { $0.count > 1 }
    }

    private func cosine(_ a: [Double], _ b: [Double]) -> Double {
        guard a.count == b.count, !a.isEmpty else { return 0 }
        var dot = 0.0
        var normA = 0.0
        var normB = 0.0
        for index in a.indices {
            dot += a[index] * b[index]
            normA += a[index] * a[index]
            normB += b[index] * b[index]
        }
        let denominator = sqrt(normA) * sqrt(normB)
        return denominator > 0 ? dot / denominator : 0
    }
}
