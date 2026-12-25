import Foundation

/// Fuzzy-замена слов из словаря по образцу Handy (apply_custom_words):
/// n-граммы до 3 слов, Levenshtein + фонетическая нормализация,
/// сохранение пунктуации префикс/суффикс и регистра исходного слова.
/// Ловит «гроб» → «Грок», «энвидиа» → «NVIDIA», «икс ю эс доллар» → «XAUUSD».
enum FuzzyWordCorrector {
    /// Порог: доля расстояния редактирования (0.0 = точно, 1.0 = всё подходит).
    static let threshold: Double = 0.4

    /// Частые слова, которые fuzzy-проход НЕ должен переписывать
    /// (иначе «привет» → «пришёл», «бот» → «борт» и т.п.).
    static let stopWords: Set<String> = [
        "привет", "пока", "да", "нет", "это", "как", "что", "где", "кто",
        "так", "там", "тут", "вот", "уже", "ещё", "еще", "или", "для",
        "без", "при", "про", "через", "очень", "всегда", "никогда", "потом",
        "тогда", "когда", "потому", "поэтому", "можно", "нужно", "надо",
        "буду", "быть", "есть", "было", "были", "будет", "будто", "чтобы",
        "этот", "эта", "эти", "тот", "та", "те", "мой", "моя", "моё",
        "твой", "свой", "наш", "ваш", "их", "его", "её", "ее", "мы", "вы",
        "они", "он", "она", "оно", "я", "ты", "но", "а", "и", "в", "во",
        "на", "не", "ни", "по", "со", "от", "до", "за", "из", "к", "с", "у", "о",
        "the", "and", "for", "with", "this", "that", "from", "have", "are",
        "was", "were", "will", "would", "could", "should", "can", "not",
        "get", "got", "let", "set", "put", "out", "off", "all", "any",
    ]

    static func apply(_ text: String, replacements: [GlossaryReplacement]) -> String {
        guard !replacements.isEmpty else { return text }
        let keys = replacements.enumerated().flatMap { buildKeys(for: $0.element, index: $0.offset) }
        // Переводы строк — границы предложений от пауз: обрабатываем построчно
        // и сохраняем \n как есть.
        let lines = text.components(separatedBy: "\n")
        return lines.map { applyToLine($0, replacements: replacements, keys: keys) }
            .joined(separator: "\n")
    }

    private static func applyToLine(_ line: String,
                                     replacements: [GlossaryReplacement],
                                     keys: [Key]) -> String {
        let words = line.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard !words.isEmpty else { return line }
        var result: [String] = []
        var i = 0
        while i < words.count {
            var best: (n: Int, replacement: GlossaryReplacement, score: Double)?
            for n in stride(from: min(3, words.count - i), through: 1, by: -1) {
                let ngramWords = Array(words[i..<i + n])
                // Не склеиваем через пунктуацию: «B, che» — граница.
                if ngramWords.dropLast().contains(where: { !punctuationSuffix($0).isEmpty }) {
                    continue
                }
                let ngram = ngramWords.map { normalizeKey($0) }.joined()
                guard !ngram.isEmpty else { continue }
                // Стоп-слово — не трогаем (только точное совпадение с ключом).
                let isStop = stopWords.contains(ngram)
                if let match = findBest(ngram, replacements: replacements, keys: keys, allowFuzzy: !isStop) {
                    if best == nil || match.score < best!.score {
                        best = (n, match.replacement, match.score)
                    }
                }
            }
            if let best {
                let ngramWords = Array(words[i..<i + best.n])
                let prefix = punctuationPrefix(ngramWords[0])
                let suffix = punctuationSuffix(ngramWords[best.n - 1])
                result.append(prefix + preserveCase(ngramWords[0], best.replacement.written) + suffix)
                i += best.n
            } else {
                result.append(words[i])
                i += 1
            }
        }
        return result.joined(separator: " ")
    }

    private struct Key {
        let replacementIndex: Int
        let normalized: String
    }

    private static func buildKeys(for replacement: GlossaryReplacement, index: Int) -> [Key] {
        // Тождественные пары («пришёл» → «пришёл») нужны только как подсказки
        // распознавателю (contextualStrings); в fuzzy-проходе они вредны —
        // «прием» (расстояние 0.33 до «пришёл») переписывался в «пришёл».
        let spoken = replacement.spoken.trimmingCharacters(in: .whitespaces)
        let written = replacement.written.trimmingCharacters(in: .whitespaces)
        guard spoken != written else { return [] }
        var result: [Key] = []
        for spoken in [replacement.spoken, replacement.written] {
            let normalized = normalizeKey(spoken)
            guard !normalized.isEmpty else { continue }
            if !result.contains(where: { $0.normalized == normalized }) {
                result.append(Key(replacementIndex: index, normalized: normalized))
            }
        }
        return result
    }

    private static func findBest(_ candidate: String,
                                  replacements: [GlossaryReplacement],
                                  keys: [Key],
                                  allowFuzzy: Bool) -> (replacement: GlossaryReplacement, score: Double)? {
        guard !candidate.isEmpty, candidate.count <= 50 else { return nil }
        var best: (GlossaryReplacement, Double)?
        for key in keys {
            // Точное совпадение всегда разрешено — даже для стоп-слов.
            if candidate == key.normalized {
                let score = 0.0
                if best == nil || score < best!.1 {
                    best = (replacements[key.replacementIndex], score)
                }
                continue
            }
            guard allowFuzzy else { continue }
            let lenDiff = abs(candidate.count - key.normalized.count)
            let maxLen = max(candidate.count, key.normalized.count)
            if Double(lenDiff) > max(2.0, Double(maxLen) * 0.25) { continue }
            let dist = levenshtein(candidate, key.normalized)
            var score = Double(dist) / Double(maxLen)
            // Фонетическое совпадение (гроб/грок, энвидиа/энвидия) — бонус.
            if phoneticKey(candidate) == phoneticKey(key.normalized) {
                score -= 0.15
            }
            if score <= threshold, best == nil || score < best!.1 {
                best = (replacements[key.replacementIndex], score)
            }
        }
        return best
    }

    /// Нормализованный ключ: только буквы/цифры, строчные, Ъ/Ь/Ё отброшены.
    static func normalizeKey(_ word: String) -> String {
        word.lowercased().filter { $0.isLetter || $0.isNumber }
            .replacingOccurrences(of: "ё", with: "е")
            .replacingOccurrences(of: "ъ", with: "")
            .replacingOccurrences(of: "ь", with: "")
    }

    /// Фонетический ключ: сводит парные звонкие/глухие согласные к одному
    /// классу (б/п, г/к, д/т, ж/ш, з/с, в/ф), щ → ш, ы → и, э/ё → е, й → и.
    /// Сближает «гроб»/«гроп», «энвидиа»/«энвидия», «чат жпт»/«чат гпт».
    static func phoneticKey(_ word: String) -> String {
        var result = ""
        for char in normalizeKey(word) {
            switch char {
            case "б", "п": result += "п"
            case "г", "к": result += "к"
            case "д", "т": result += "т"
            case "ж", "ш": result += "ш"
            case "з", "с": result += "с"
            case "в", "ф": result += "ф"
            case "щ": result += "ш"
            case "ы", "й": result += "и"
            case "э", "ё": result += "е"
            case "ъ", "ь": break
            default: result.append(char)
            }
        }
        return result
    }

    private static func levenshtein(_ a: String, _ b: String) -> Int {
        let aChars = Array(a), bChars = Array(b)
        if aChars.isEmpty { return bChars.count }
        if bChars.isEmpty { return aChars.count }
        var prev = Array(0...bChars.count)
        var curr = Array(repeating: 0, count: bChars.count + 1)
        for i in 1...aChars.count {
            curr[0] = i
            for j in 1...bChars.count {
                let cost = aChars[i - 1] == bChars[j - 1] ? 0 : 1
                curr[j] = min(prev[j] + 1, curr[j - 1] + 1, prev[j - 1] + cost)
            }
            swap(&prev, &curr)
        }
        return prev[bChars.count]
    }

    private static func punctuationPrefix(_ word: String) -> String {
        String(word.prefix(while: { !$0.isLetter && !$0.isNumber }))
    }

    private static func punctuationSuffix(_ word: String) -> String {
        var suffix = ""
        for char in word.reversed() {
            if char.isLetter || char.isNumber { break }
            suffix = String(char) + suffix
        }
        return suffix
    }

    private static func preserveCase(_ original: String, _ replacement: String) -> String {
        let letters = original.filter(\.isLetter)
        guard !letters.isEmpty else { return replacement }
        if letters.allSatisfy({ $0.isUppercase }) {
            return replacement.uppercased()
        }
        if letters.first?.isUppercase == true {
            var chars = Array(replacement)
            if let first = chars.first, first.isLetter {
                chars[0] = Character(first.uppercased())
            }
            return String(chars)
        }
        return replacement
    }
}
