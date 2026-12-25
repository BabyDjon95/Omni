import Foundation

/// Локализация виджета: язык читается из App Group (его пишет приложение
/// при смене языка), по умолчанию — язык системы.
enum WidgetL10n {
    static func text(_ key: String) -> String {
        let defaults = UserDefaults(suiteName: "group.com.omni.app")
        let language = defaults?.string(forKey: "widget.language")
            ?? (Locale.preferredLanguages.first?.hasPrefix("ru") == true ? "ru" : "en")
        guard language == "en" else { return key }
        return en[key] ?? key
    }

    private static let en: [String: String] = [
        "Omni готов к работе": "Omni is ready",
        "Пока нет диктовок": "No dictations yet",
        "диктовок · %d в буфере": "%d dictations · %d in clipboard",
        "диктовок": "dictations",
        "Последняя расшифровка": "Last transcript",
        "%@ · %d в буфере": "%@ · %d in clipboard",
        "Статистика диктовки и буфера обмена.": "Dictation and clipboard statistics.",
    ]
}

func WL(_ key: String) -> String {
    WidgetL10n.text(key)
}

func WLF(_ key: String, _ args: CVarArg...) -> String {
    String(format: WidgetL10n.text(key), locale: Locale(identifier: "en_US"), arguments: args)
}
