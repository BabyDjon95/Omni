import Foundation

struct GlossaryReplacement: Identifiable, Codable, Equatable {
    var id = UUID()
    var spoken: String   // как услышано: "энвидиа"
    var written: String  // как пишется: "NVIDIA"
}

/// Словарь брендов/терминов + эвристика пунктуации.
/// SFSpeechRecognizer пунктуацию ставит неровно, поэтому чистим пост-обработкой.
final class GlossaryStore: ObservableObject {
    @Published var replacements: [GlossaryReplacement] = []
    @Published var autoPunctuation = true

    private let storageKey = "omni.glossary.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode([GlossaryReplacement].self, from: data) {
            replacements = decoded
        } else {
            replacements = Self.defaults
        }
    }

    func save() {
        if let data = try? JSONEncoder().encode(replacements) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    /// Подсказки языковой модели (contextualStrings): слова из словаря
    /// (как пишутся и как слышатся) + базовый набор частых слов, которые
    /// распознаватель склонен сливать в гомофоны («притих» → «питон»).
    /// Чем точнее подсказки, тем реже модель подменяет редкое слово
    /// частотным ещё на этапе распознавания.
    var contextualStrings: [String] {
        var seen = Set<String>()
        var result: [String] = []
        let add = { (word: String) in
            let trimmed = word.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { return }
            result.append(trimmed)
        }
        for replacement in replacements {
            add(replacement.written)
            add(replacement.spoken)
        }
        // Базовый набор: частые слова и их гомофоны, которые модель путает.
        for word in Self.baseVocabulary {
            add(word)
        }
        return result
    }

    static let baseVocabulary: [String] = [
        "притих", "пришёл", "пришлось", "пришло", "приходит", "приезжал",
        "python", "бот", "грок", "робот",
        "сейчас", "через", "сегодня", "завтра", "вчера",
        "нельзя", "можешь", "можно", "нужно",
        "поэтому", "потому", "потом",
        "именно", "значит", "вообще", "совсем", "точнее",
        "сразу", "сразу же",
        "хочу", "хотим", "могу", "можем", "сказал", "сказала", "скажем",
        "делать", "сделал", "сделаю", "делает",
        "начать", "начинать", "закончить",
        "деньги", "деньгам", "деньгами", "деньгах",
        "работа", "работать", "работу", "работает",
        "время", "времени", "временем",
        "только", "только что",
        "даже", "очень",
        "самый", "самая", "самое", "самые",
        "наверное", "конечно",
        "привет", "пока", "спасибо", "пожалуйста", "извините",
    ]

    static let defaults: [GlossaryReplacement] = [
        .init(spoken: "гроб", written: "Грок"),
        .init(spoken: "грок", written: "Грок"),
        .init(spoken: "икс ю эс доллар", written: "XAUUSD"),
        .init(spoken: "энвидиа", written: "NVIDIA"),
        .init(spoken: "чат жпт", written: "ChatGPT"),
        .init(spoken: "эй ай", written: "AI"),
        .init(spoken: "питон", written: "Python"),
        .init(spoken: "джей эс", written: "JavaScript"),
        .init(spoken: "айфон", written: "iPhone"),
        .init(spoken: "макбук", written: "MacBook"),
        .init(spoken: "вай фай", written: "Wi-Fi"),
        .init(spoken: "ютуб", written: "YouTube"),
        .init(spoken: "телеграм", written: "Telegram"),
        .init(spoken: "вайбер", written: "Viber"),
        .init(spoken: "гугл", written: "Google"),
        .init(spoken: "эппл", written: "Apple"),
        .init(spoken: "майкрософт", written: "Microsoft"),
    ]

    func add(spoken: String, written: String) {
        let spoken = spoken.trimmingCharacters(in: .whitespaces)
        let written = written.trimmingCharacters(in: .whitespaces)
        guard !spoken.isEmpty, !written.isEmpty else { return }
        replacements.append(.init(spoken: spoken, written: written))
        save()
    }

    func remove(_ replacement: GlossaryReplacement) {
        replacements.removeAll { $0.id == replacement.id }
        save()
    }

    /// Один сегмент распознавания с таймкодами (SFTranscriptionSegment).
    struct Segment {
        let text: String
        let start: Double
        let duration: Double
    }

    /// Склеивает сегменты по паузам: долгая пауза — новое предложение,
    /// средняя — запятая. Затем прогоняет через process() (бренды, слова-пунктуация).
    func processSegments(_ segments: [Segment]) -> String {
        var text = ""
        var previousEnd: Double?
        for segment in segments {
            let word = segment.text.trimmingCharacters(in: .whitespaces)
            guard !word.isEmpty else { continue }
            if let previousEnd {
                let gap = segment.start - previousEnd
                if gap >= 0.6 {
                    text += "\n"
                } else if gap >= 0.35 {
                    text += ", "
                } else {
                    text += " "
                }
            }
            text += word
            previousEnd = segment.start + segment.duration
        }
        guard !text.isEmpty else { return "" }
        return process(text)
    }

    func process(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return text }

        // Словесные знаки препинания -> символы (до замен брендов).
        // «точка» намеренно не заменяется: слово слишком частое в обычной
        // речи («критическая точка роста»). Для конца предложения есть
        // авто-пунктуация и «новая строка».
        text = replaceWholeWord(text, "вопросительный знак", "?")
        text = replaceWholeWord(text, "восклицательный знак", "!")
        text = replaceWholeWord(text, "запятая", ",")
        text = replaceWholeWord(text, "новая строка", "\n")

        // Бренды: самые длинные фразы первыми, чтобы "икс ю эс доллар"
        // применился раньше коротких замен.
        for r in replacements.sorted(by: { $0.spoken.count > $1.spoken.count }) {
            text = replaceWholeWord(text, r.spoken, r.written)
        }

        // Fuzzy-проход (по образцу Handy): ловит гомофоны и опечатки
        // распознавателя — «гроб» → «Грок», «энвидия» → «NVIDIA».
        text = FuzzyWordCorrector.apply(text, replacements: replacements)

        // Сливаем пробелы перед знаками, появившимися из словесных замен.
        text = text.replacingOccurrences(of: " ?", with: "?")
            .replacingOccurrences(of: " !", with: "!")
            .replacingOccurrences(of: " .", with: ".")
            .replacingOccurrences(of: " ,", with: ",")

        if autoPunctuation {
            text = punctuate(text)
        }
        return text
    }

    private func replaceWholeWord(_ text: String, _ phrase: String, _ replacement: String) -> String {
        guard !phrase.isEmpty else { return text }
        let pattern = "\\b" + NSRegularExpression.escapedPattern(for: phrase) + "\\b"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return text
        }
        return regex.stringByReplacingMatches(
            in: text, range: NSRange(text.startIndex..., in: text),
            withTemplate: NSRegularExpression.escapedTemplate(for: replacement))
    }

    private func punctuate(_ text: String) -> String {
        let questionWords: Set<String> = [
            "что", "как", "почему", "зачем", "куда", "откуда", "когда",
            "кто", "кого", "чей", "сколько", "какой", "какая", "какое",
            "какие", "каким", "какую", "правда", "ли",
        ]
        // Построчно: каждое предложение начинается с заглавной и
        // заканчивается . или ? (вопрос — по вопросительному слову).
        return text.split(separator: "\n", omittingEmptySubsequences: true)
            .map { line in
                var sentence = String(line).trimmingCharacters(in: .whitespaces)
                if let first = sentence.first, first.isLetter {
                    sentence = String(first).uppercased() + sentence.dropFirst()
                }
                guard let last = sentence.last, !".?!…".contains(last) else {
                    return sentence
                }
                let lastWord = sentence.split(whereSeparator: { $0.isWhitespace })
                    .last.map { String($0).lowercased() } ?? ""
                return sentence + (questionWords.contains(lastWord) ? "?" : ".")
            }
            .joined(separator: "\n")
    }
}
