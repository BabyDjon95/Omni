import Foundation

/// Локальная модель диктовки из встроенного каталога.
/// Файлы — GGUF для рантайма transcribe.cpp; размеры и sha256 сверены с Hugging Face.
struct LocalModel: Identifiable, Equatable {
    enum Role: String {
        case recommended
        case accurate
        case faster
        case extra
    }

    let id: String
    let name: String
    let role: Role
    let descriptionKey: String
    let fileName: String
    let sizeBytes: Int64
    let sha256: String
    let url: URL
    let fallbackURL: URL?
    /// Коды языков, для которых есть оценка (ru, en).
    let languages: [String]
    /// WER в процентах по языкам (меньше — лучше).
    let wer: [String: Double]
    /// F1 пунктуации в процентах по языкам (больше — лучше); nil — не измерялось.
    let punctF1: [String: Double]
    let license: String
    let tagKeys: [String]

    init(id: String, name: String, role: Role, description: String, fileName: String,
         sizeBytes: Int64, sha256: String, url: URL, fallbackURL: URL?,
         languages: [String], wer: [String: Double], punctF1: [String: Double],
         license: String, tags: [String]) {
        self.id = id
        self.name = name
        self.role = role
        self.descriptionKey = description
        self.fileName = fileName
        self.sizeBytes = sizeBytes
        self.sha256 = sha256
        self.url = url
        self.fallbackURL = fallbackURL
        self.languages = languages
        self.wer = wer
        self.punctF1 = punctF1
        self.license = license
        self.tagKeys = tags
    }

    var description: String { L(descriptionKey) }
    var tags: [String] { tagKeys.map { L($0) } }

    var roleTitle: String {
        switch role {
        case .recommended: return L("Рекомендуемая")
        case .accurate: return L("Точнее")
        case .faster: return L("Быстрее")
        case .extra: return ""
        }
    }

    var sizeText: String { Self.formatBytes(sizeBytes) }

    /// Буква оценки по WER, как у Handy: A < 5%, B < 10%, C < 20%, D < 30%, иначе F.
    func grade(for lang: String) -> String? {
        guard let error = wer[lang] else { return nil }
        switch error {
        case ..<5: return "A"
        case ..<10: return "B"
        case ..<20: return "C"
        case ..<30: return "D"
        default: return "F"
        }
    }

    func werText(for lang: String) -> String? {
        guard let error = wer[lang] else { return nil }
        return String(format: "%.2f%%", error)
    }

    /// «90.9 / 89.6» для ru/en, если измерялось.
    var punctText: String? {
        let values = languages.compactMap { punctF1[$0] }
        guard !values.isEmpty else { return nil }
        return values.map { String(format: "%.1f", $0) }.joined(separator: " / ")
    }

    static func formatBytes(_ bytes: Int64) -> String {
        let mb = Double(bytes) / 1_000_000
        if mb >= 1000 {
            return LF("%.2f ГБ", mb / 1000)
        }
        return LF("%.0f МБ", mb)
    }
}

/// Встроенный каталог: три рекомендованные модели для ru+en и запасные.
enum ModelCatalog {
    private static let huggingFace = "https://huggingface.co"
    private static let mirror = "https://hf-mirror.com"

    private static func urls(repo: String, file: String) -> (URL, URL?) {
        let primary = URL(string: "\(huggingFace)/\(repo)/resolve/main/\(file)")!
        let fallback = URL(string: "\(mirror)/\(repo)/resolve/main/\(file)")
        return (primary, fallback)
    }

    static let all: [LocalModel] = {
        var models: [LocalModel] = []

        // 1. Рекомендуемая — лучший русский + английский в одном файле.
        do {
            let file = "gigaam-v4-e2e-rnnt-Q8_0.gguf"
            let (url, fallback) = urls(repo: "handy-computer/gigaam-v4-e2e-rnnt-gguf", file: file)
            models.append(LocalModel(
                id: "gigaam-v4",
                name: "GigaAM-v4 E2E RNN-T",
                role: .recommended,
                description: "Лучший русский и английский в одном файле: пунктуация, заглавные, цифры и латинские термины (PostgreSQL, Docker).",
                fileName: file,
                sizeBytes: 255_076_352,
                sha256: "debd6179b9948beba5c60c0944285e577f732610dd50dee1233884e4b46e3e29",
                url: url,
                fallbackURL: fallback,
                languages: ["ru", "en"],
                wer: ["ru": 5.99, "en": 7.28],
                punctF1: [:],
                license: "MIT",
                tags: ["Пунктуация", "Цифры", "Латиница", "Стриминг"]))
        }

        // 2. Точнее — лучшая пунктуация и 21 язык.
        do {
            let file = "gigaam-multilingual-v2-e2e-rnnt-Q8_0.gguf"
            let (url, fallback) = urls(repo: "handy-computer/gigaam-multilingual-v2-e2e-rnnt-gguf", file: file)
            models.append(LocalModel(
                id: "gigaam-multilingual-v2",
                name: "GigaAM Multilingual-v2",
                role: .accurate,
                description: "Самая точная пунктуация (F1 90.9 ru / 89.6 en) и 21 язык. Чуть тяжелее и медленнее базовой.",
                fileName: file,
                sizeBytes: 827_548_800,
                sha256: "7918692c4479aef98a73df426df7d0487919676880f5ce667d8c484413cfaf03",
                url: url,
                fallbackURL: fallback,
                languages: ["ru", "en"],
                wer: ["ru": 2.30, "en": 5.42],
                punctF1: ["ru": 90.93, "en": 89.55],
                license: "MIT",
                tags: ["21 язык", "Пунктуация", "Цифры", "Стриминг"]))
        }

        // 3. Быстрее — Parakeet Ultra на Apple Silicon.
        do {
            let file = "parakeet-ultra-Q8_0.gguf"
            let (url, fallback) = urls(repo: "handy-computer/parakeet-ultra-gguf", file: file)
            models.append(LocalModel(
                id: "parakeet-ultra",
                name: "Parakeet Ultra",
                role: .faster,
                description: "Быстрее всех на Apple Silicon, лучший английский. Пунктуация и регистр есть, числа пишет словами.",
                fileName: file,
                sizeBytes: 740_363_168,
                sha256: "007a59761e9258779f189df396b50d12b83bb5b79e66df4b955c230d2f2a0a59",
                url: url,
                fallbackURL: fallback,
                languages: ["ru", "en"],
                wer: ["ru": 5.21, "en": 3.55],
                punctF1: ["ru": 89.45, "en": 89.17],
                license: "CC-BY-4.0",
                tags: ["25 языков", "Пунктуация", "Быстро"]))
        }

        // Запасные модели — «Показать все».
        do {
            let file = "whisper-large-v3-turbo-Q8_0.gguf"
            let (url, fallback) = urls(repo: "handy-computer/whisper-large-v3-turbo-gguf", file: file)
            models.append(LocalModel(
                id: "whisper-large-v3-turbo",
                name: "Whisper Large v3 Turbo",
                role: .extra,
                description: "99 языков и перевод на английский. Русский заметно слабее GigaAM, но покрытие языков максимальное.",
                fileName: file,
                sizeBytes: 886_381_728,
                sha256: "257aa7ec9121c22c167d5e2c49e3e76b4ba0e6e27ebc13074eba0a80f8190220",
                url: url,
                fallbackURL: fallback,
                languages: ["ru", "en"],
                wer: ["ru": 5.90, "en": 4.40],
                punctF1: ["ru": 87.79, "en": 79.07],
                license: "MIT",
                tags: ["99 языков", "Перевод"]))
        }
        do {
            let file = "whisper-small-Q8_0.gguf"
            let (url, fallback) = urls(repo: "handy-computer/whisper-small-gguf", file: file)
            models.append(LocalModel(
                id: "whisper-small",
                name: "Whisper Small",
                role: .extra,
                description: "Лёгкая модель на 99 языков для слабых машин. Точность ниже, зато быстро и мало места.",
                fileName: file,
                sizeBytes: 269_751_136,
                sha256: "9b9c8811bbcc82a7766f0fb0925614bdacb0923b2cc630daeac17108b655b860",
                url: url,
                fallbackURL: fallback,
                languages: ["ru", "en"],
                wer: ["ru": 11.90, "en": 6.50],
                punctF1: [:],
                license: "MIT",
                tags: ["99 языков", "Лёгкая"]))
        }
        do {
            let file = "Qwen3-ASR-0.6B-Q8_0.gguf"
            let (url, fallback) = urls(repo: "handy-computer/Qwen3-ASR-0.6B-gguf", file: file)
            models.append(LocalModel(
                id: "qwen3-asr-0.6b",
                name: "Qwen3-ASR 0.6B",
                role: .extra,
                description: "30 языков, уверенный английский. На живой русской речи ошибается чаще GigaAM.",
                fileName: file,
                sizeBytes: 850_423_456,
                sha256: "f081b2d5e23bd669d92cc331d722a8a0681943b8e6f34b48996fd5c319b5acd8",
                url: url,
                fallbackURL: fallback,
                languages: ["ru", "en"],
                wer: ["ru": 10.30, "en": 4.20],
                punctF1: [:],
                license: "Apache-2.0",
                tags: ["30 языков"]))
        }
        do {
            let file = "canary-1b-v2-Q8_0.gguf"
            let (url, fallback) = urls(repo: "handy-computer/canary-1b-v2-gguf", file: file)
            models.append(LocalModel(
                id: "canary-1b-v2",
                name: "Canary 1B v2",
                role: .extra,
                description: "25 европейских языков, числа цифрами (ITN) и перевод на английский. Язык нужно задавать вручную.",
                fileName: file,
                sizeBytes: 1_144_290_016,
                sha256: "224f83d1bc487b3303b495a7d6874912fdece93de19d1a04b550829c30a5d289",
                url: url,
                fallbackURL: fallback,
                languages: ["ru", "en"],
                wer: ["ru": 7.80, "en": 4.50],
                punctF1: [:],
                license: "CC-BY-4.0",
                tags: ["25 языков", "ITN", "Перевод"]))
        }

        return models
    }()

    /// Три карточки мастера: рекомендуемая, точнее, быстрее.
    static var featured: [LocalModel] {
        all.filter { $0.role != .extra }
    }

    /// Остальные модели для «Показать все».
    static var extras: [LocalModel] {
        all.filter { $0.role == .extra }
    }

    static func model(id: String?) -> LocalModel? {
        guard let id else { return nil }
        return all.first { $0.id == id }
    }
}
