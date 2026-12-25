import Foundation

/// Одноразовая миграция данных из старого bundle id `com.voxclip.app`
/// (до переименования в Omni): настройки, буфер, история диктовок, словарь,
/// язык интерфейса и флаг пройденного мастера. Новые ключи `omni.*` имеют
/// приоритет — миграция ничего не перезаписывает.
enum LegacyMigration {
    static func runIfNeeded() {
        let defaults = UserDefaults.standard
        guard let old = UserDefaults(suiteName: "com.voxclip.app") else { return }

        let pairs: [(old: String, new: String)] = [
            ("voxclip.settings.v1", "omni.settings.v1"),
            ("voxclip.clipboard.v1", "omni.clipboard.v1"),
            ("voxclip.dictation.history.v1", "omni.dictation.history.v1"),
            ("voxclip.glossary.v1", "omni.glossary.v1"),
            ("voxclip.onboarding.v1", "omni.onboarding.v1"),
        ]
        for pair in pairs where defaults.object(forKey: pair.new) == nil {
            if let value = old.object(forKey: pair.old) {
                defaults.set(value, forKey: pair.new)
            }
        }
        if defaults.object(forKey: "omni.language") == nil,
           let language = old.string(forKey: "omni.language") {
            defaults.set(language, forKey: "omni.language")
        }
    }
}
