import Foundation
import WidgetKit

/// Публикует статистику для виджета Omni через App Group.
/// Если App Group недоступна (dev-подпись без entitlement), запись
/// игнорируется, а виджет показывает пустое состояние.
@MainActor
enum WidgetBridge {
    static let suiteName = "group.com.omni.app"

    static func sync(dictation: DictationEngine,
                     clipboard: ClipboardManager,
                     settings: AppSettings) {
        guard let defaults = UserDefaults(suiteName: suiteName) else { return }
        defaults.set(dictation.history.entries.count, forKey: "widget.dictations")
        defaults.set(clipboard.entries.count, forKey: "widget.clipboard")
        defaults.set(dictation.history.entries.first?.text ?? "",
                     forKey: "widget.lastDictation")
        defaults.set(settings.binding(for: .dictation)?.display ?? "⌥Space",
                     forKey: "widget.hotkey")
        defaults.set(L10n.shared.language.rawValue, forKey: "widget.language")
        WidgetCenter.shared.reloadAllTimelines()
    }
}
