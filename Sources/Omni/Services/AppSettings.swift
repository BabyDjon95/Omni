import CoreGraphics
import Foundation
import ServiceManagement

enum HotKeyAction: String, Codable, CaseIterable, Identifiable {
    case dictation
    case screenshotRegionClipboard
    case screenshotRegionEditor
    case screenshotFullClipboard
    case screenshotFullEditor
    case clipboard
    case palette

    var id: String { rawValue }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        if raw == "screenshot" {
            self = .screenshotRegionEditor
            return
        }
        guard let action = HotKeyAction(rawValue: raw) else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unknown HotKeyAction: \(raw)")
        }
        self = action
    }

    var title: String {
        switch self {
        case .dictation: return L("Диктовка")
        case .screenshotRegionClipboard: return L("Скриншот области — в буфер")
        case .screenshotRegionEditor: return L("Скриншот области — в редактор")
        case .screenshotFullClipboard: return L("Скриншот экрана — в буфер")
        case .screenshotFullEditor: return L("Скриншот экрана — в редактор")
        case .clipboard: return L("Показать буфер")
        case .palette: return L("Командная палитра")
        }
    }

    var icon: String {
        switch self {
        case .dictation: return "mic.fill"
        case .screenshotRegionClipboard: return "viewfinder"
        case .screenshotRegionEditor: return "rectangle.dashed"
        case .screenshotFullClipboard: return "photo.on.rectangle"
        case .screenshotFullEditor: return "camera.viewfinder"
        case .clipboard: return "doc.on.doc"
        case .palette: return "command"
        }
    }
}

/// Одна привязка: виртуальный код клавиши + битовая маска модификаторов
/// (Carbon: cmd=256, shift=512, option=2048, control=4096).
struct HotKeyBinding: Codable, Equatable, Identifiable {
    var action: HotKeyAction
    var keyCode: UInt32
    var modifiers: UInt32

    var id: String { action.rawValue }

    /// Одиночная клавиша-модификатор (правый ⌘, левый ⌥, Fn и т.п.)
    /// без комбинации — её ловит HotKeyManager по flagsChanged.
    var isModifierOnly: Bool {
        modifiers == 0 && KeyBindingDisplay.modifierKeyCodes.contains(keyCode)
    }

    var display: String {
        if modifiers == 0, let name = KeyBindingDisplay.modifierKeyName(for: keyCode) {
            return name
        }
        var parts: [String] = []
        if modifiers & 4096 != 0 { parts.append("⌃") }
        if modifiers & 2048 != 0 { parts.append("⌥") }
        if modifiers & 512 != 0 { parts.append("⇧") }
        if modifiers & 256 != 0 { parts.append("⌘") }
        parts.append(KeyBindingDisplay.keyName(for: keyCode))
        return parts.joined(separator: "")
    }
}

enum KeyBindingDisplay {
    static func keyName(for code: UInt32) -> String {
        // Физические коды kVK_* из HIToolbox/Events.h.
        switch code {
        case 0x00: return "A"
        case 0x01: return "S"
        case 0x02: return "D"
        case 0x03: return "F"
        case 0x04: return "H"
        case 0x05: return "G"
        case 0x06: return "Z"
        case 0x07: return "X"
        case 0x08: return "C"
        case 0x09: return "V"
        case 0x0A: return "§"
        case 0x0B: return "B"
        case 0x0C: return "Q"
        case 0x0D: return "W"
        case 0x0E: return "E"
        case 0x0F: return "R"
        case 0x10: return "Y"
        case 0x11: return "T"
        case 0x12: return "1"
        case 0x13: return "2"
        case 0x14: return "3"
        case 0x15: return "4"
        case 0x16: return "6"
        case 0x17: return "5"
        case 0x18: return "="
        case 0x19: return "9"
        case 0x1A: return "7"
        case 0x1B: return "-"
        case 0x1C: return "8"
        case 0x1D: return "0"
        case 0x1E: return "]"
        case 0x1F: return "O"
        case 0x20: return "U"
        case 0x21: return "["
        case 0x22: return "I"
        case 0x23: return "P"
        case 0x25: return "L"
        case 0x26: return "J"
        case 0x27: return "'"
        case 0x28: return "K"
        case 0x29: return ";"
        case 0x2A: return "\\"
        case 0x2B: return ","
        case 0x2C: return "/"
        case 0x2D: return "N"
        case 0x2E: return "M"
        case 0x2F: return "."
        case 0x24: return "↵"
        case 0x30: return "⇥"
        case 0x31: return "Space"
        case 0x33: return "⌫"
        case 0x35: return "Esc"
        case 0x36: return "⌘"
        case 0x37: return "⌘"
        case 0x38: return "⇧"
        case 0x39: return "Caps"
        case 0x3A: return "⌥"
        case 0x3B: return "⌃"
        case 0x3C: return "⇧"
        case 0x3D: return "⌃"
        case 0x3E: return "⌥"
        case 0x3F: return "fn"
        case 0x40: return "F17"
        case 0x41: return "."
        case 0x43: return "*"
        case 0x45: return "+"
        case 0x47: return "Clear"
        case 0x4B: return "/"
        case 0x4C: return "Enter"
        case 0x4E: return "-"
        case 0x4F: return "F18"
        case 0x50: return "F19"
        case 0x51: return "="
        case 0x52: return "0"
        case 0x53: return "1"
        case 0x54: return "2"
        case 0x55: return "3"
        case 0x56: return "4"
        case 0x57: return "5"
        case 0x58: return "6"
        case 0x59: return "7"
        case 0x5A: return "F20"
        case 0x5B: return "8"
        case 0x5C: return "9"
        case 0x60: return "F5"
        case 0x61: return "F6"
        case 0x62: return "F7"
        case 0x63: return "F3"
        case 0x64: return "F8"
        case 0x65: return "F9"
        case 0x67: return "F11"
        case 0x69: return "F13"
        case 0x6A: return "F16"
        case 0x6B: return "F14"
        case 0x6D: return "F10"
        case 0x6E: return "Menu"
        case 0x6F: return "F12"
        case 0x71: return "F15"
        case 0x72: return "Help"
        case 0x73: return "Home"
        case 0x74: return "PgUp"
        case 0x75: return "Del"
        case 0x76: return "F4"
        case 0x77: return "End"
        case 0x78: return "F2"
        case 0x79: return "PgDn"
        case 0x7A: return "F1"
        case 0x7B: return "←"
        case 0x7C: return "→"
        case 0x7D: return "↓"
        case 0x7E: return "↑"
        case 0x32: return "`"
        default: return "Key \(code)"
        }
    }

    /// Коды клавиш-модификаторов (kVK_* из HIToolbox/Events.h).
    static let modifierKeyCodes: Set<UInt32> = [54, 55, 56, 58, 59, 60, 61, 62, 63]

    /// Отдельные F1–F20 — их можно биндить без модификатора.
    static let functionKeyCodes: Set<UInt32> = [
        122, 120, 99, 118, 96, 97, 98, 100, 101, 109,
        103, 111, 105, 107, 113, 106, 64, 79, 80, 90,
    ]

    /// Маска CGEventFlags для клавиши-модификатора (nil — обычная клавиша).
    static func modifierFlagMask(for code: UInt32) -> CGEventFlags? {
        switch code {
        case 54, 55: return .maskCommand
        case 56, 60: return .maskShift
        case 58, 61: return .maskAlternate
        case 59, 62: return .maskControl
        case 63: return .maskSecondaryFn
        default: return nil
        }
    }

    static func modifierKeyName(for code: UInt32) -> String? {
        switch code {
        case 54: return L("Правый ⌘")
        case 55: return L("Левый ⌘")
        case 56: return L("Левый ⇧")
        case 60: return L("Правый ⇧")
        case 58: return L("Левый ⌥")
        case 61: return L("Правый ⌥")
        case 59: return L("Левый ⌃")
        case 62: return L("Правый ⌃")
        case 63: return "fn"
        default: return nil
        }
    }
}

/// Режим активации диктовки по образцу Handy:
/// - toggle: нажатие включает, следующее нажатие выключает
/// - pushToTalk: держать — записывать, отпустить — стоп
/// - holdOrToggle: держать дольше порога — push-to-talk, короткое нажатие — lock до следующего нажатия
enum ShortcutActivation: String, Codable, CaseIterable, Identifiable {
    case toggle, pushToTalk
    /// Старое значение из сохранений; мигрируется в `.toggle` при загрузке.
    case holdOrToggle

    var id: String { rawValue }

    /// В интерфейсе только два режима: нажал/нажал и рация (удерживать).
    static var allCases: [ShortcutActivation] { [.toggle, .pushToTalk] }

    var label: String {
        switch self {
        case .toggle: return L("Нажал — диктуешь, нажал ещё раз — стоп")
        case .pushToTalk: return L("Рация: держишь клавишу — запись, отпустил — стоп")
        case .holdOrToggle: return L("Удерживать или вкл/выкл")
        }
    }

    var detail: String {
        switch self {
        case .toggle: return L("Одно нажатие запускает запись, следующее — останавливает.")
        case .pushToTalk: return L("Пока клавиша удерживается, идёт запись. Отпустили — текст вставляется.")
        case .holdOrToggle: return L("Устаревший режим.")
        }
    }
}

final class AppSettings: ObservableObject {
    @Published var bindings: [HotKeyBinding] {
        didSet { save() }
    }

    @Published var dictationActivation: ShortcutActivation {
        didSet { save() }
    }

    @Published var holdThresholdMs: Int {
        didSet { save() }
    }

    @Published var localeIdentifier: String {
        didSet { save() }
    }

    @Published var autoPasteOnStop: Bool {
        didSet { save() }
    }

    /// Заглушать системный звук (mute вывода) на время диктовки.
    @Published var muteOtherAudio: Bool {
        didSet { save() }
    }

    @Published var clipboardMaxEntries: Int {
        didSet { save() }
    }

    @Published var clipboardPollInterval: Double {
        didSet { save() }
    }

    /// Запускать Omni при входе в систему (SMAppService).
    @Published var launchAtLogin: Bool {
        didSet {
            save()
            applyLaunchAtLogin()
        }
    }

    /// Ошибка регистрации login item (например, при ad-hoc подписи).
    @Published var launchAtLoginError: String?

    /// Папка, куда сохраняются скриншоты из редактора.
    @Published var screenshotSaveDirectoryPath: String {
        didSet { save() }
    }

    /// Выбранная локальная модель диктовки (id из ModelCatalog). nil — системное распознавание Apple.
    @Published var selectedModelID: String? {
        didSet { save() }
    }

    private let storageKey = "omni.settings.v1"

    init() {
        LegacyMigration.runIfNeeded()
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode(AppSettingsSnapshot.self, from: data) {
            bindings = Self.mergedBindings(decoded.bindings)
            // Новые поля — с дефолтами, чтобы старые сохранения не падали.
            let decodedMode = decoded.dictationActivation ?? .toggle
            dictationActivation = decodedMode == .holdOrToggle ? .toggle : decodedMode
            holdThresholdMs = decoded.holdThresholdMs ?? 300
            localeIdentifier = decoded.localeIdentifier
            autoPasteOnStop = decoded.autoPasteOnStop
            muteOtherAudio = decoded.muteOtherAudio ?? true
            clipboardMaxEntries = decoded.clipboardMaxEntries
            clipboardPollInterval = decoded.clipboardPollInterval
            launchAtLogin = decoded.launchAtLogin ?? Self.systemLaunchAtLogin
            screenshotSaveDirectoryPath = decoded.screenshotSaveDirectoryPath
                ?? Self.defaultScreenshotSaveDirectoryPath
            selectedModelID = decoded.selectedModelID
        } else {
            bindings = Self.defaultBindings
            dictationActivation = .toggle
            holdThresholdMs = 300
            localeIdentifier = Self.defaultLocaleIdentifier
            autoPasteOnStop = true
            muteOtherAudio = true
            clipboardMaxEntries = 100
            clipboardPollInterval = 0.5
            launchAtLogin = Self.systemLaunchAtLogin
            screenshotSaveDirectoryPath = Self.defaultScreenshotSaveDirectoryPath
            selectedModelID = nil
        }
    }

    static let defaultBindings: [HotKeyBinding] = [
        .init(action: .dictation, keyCode: 49, modifiers: 2048),             // ⌥Space
        .init(action: .screenshotRegionClipboard, keyCode: 21, modifiers: 2560), // ⌥⇧4
        .init(action: .screenshotRegionEditor, keyCode: 20, modifiers: 2560),    // ⌥⇧3
        .init(action: .screenshotFullClipboard, keyCode: 22, modifiers: 2560),   // ⌥⇧6
        .init(action: .screenshotFullEditor, keyCode: 23, modifiers: 2560),      // ⌥⇧5
        .init(action: .clipboard, keyCode: 9, modifiers: 768),                // ⌘⇧V
        .init(action: .palette, keyCode: 40, modifiers: 2304),                // ⌥⌘K
    ]

    private static func mergedBindings(_ saved: [HotKeyBinding]) -> [HotKeyBinding] {
        var result = saved
        for binding in defaultBindings where !result.contains(where: { $0.action == binding.action }) {
            result.append(binding)
        }
        return result
    }

    func binding(for action: HotKeyAction) -> HotKeyBinding? {
        bindings.first { $0.action == action }
    }

    func setBinding(_ binding: HotKeyBinding) {
        if let index = bindings.firstIndex(where: { $0.action == binding.action }) {
            bindings[index] = binding
        } else {
            bindings.append(binding)
        }
    }

    func resetBindings() {
        bindings = Self.defaultBindings
    }

    func reset() {
        bindings = Self.defaultBindings
        dictationActivation = .toggle
        holdThresholdMs = 300
        localeIdentifier = Self.defaultLocaleIdentifier
        autoPasteOnStop = true
        muteOtherAudio = true
        clipboardMaxEntries = 100
        clipboardPollInterval = 0.5
        launchAtLogin = false
        screenshotSaveDirectoryPath = Self.defaultScreenshotSaveDirectoryPath
        selectedModelID = nil
    }

    /// Язык распознавания по умолчанию — по языку системы.
    static var defaultLocaleIdentifier: String {
        let preferred = Locale.preferredLanguages.first ?? "en"
        return preferred.hasPrefix("ru") ? "ru-RU" : "en-US"
    }

    static var defaultScreenshotSaveDirectoryPath: String {
        FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first?.path
            ?? (NSHomeDirectory() + "/Desktop")
    }

    var screenshotSaveDirectoryURL: URL {
        URL(fileURLWithPath: screenshotSaveDirectoryPath, isDirectory: true)
    }

    var screenshotSaveDirectoryDisplay: String {
        let path = screenshotSaveDirectoryPath.isEmpty
            ? Self.defaultScreenshotSaveDirectoryPath
            : screenshotSaveDirectoryPath
        return path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
    }

    static var systemLaunchAtLogin: Bool {
        SMAppService.mainApp.status == .enabled
    }

    private func applyLaunchAtLogin() {
        do {
            if launchAtLogin {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else {
                if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                }
            }
            launchAtLoginError = nil
        } catch {
            launchAtLoginError = error.localizedDescription
        }
    }

    private func save() {
        let snapshot = AppSettingsSnapshot(
            bindings: bindings,
            dictationActivation: dictationActivation,
            holdThresholdMs: holdThresholdMs,
            localeIdentifier: localeIdentifier,
            autoPasteOnStop: autoPasteOnStop,
            muteOtherAudio: muteOtherAudio,
            clipboardMaxEntries: clipboardMaxEntries,
            clipboardPollInterval: clipboardPollInterval,
            launchAtLogin: launchAtLogin,
            screenshotSaveDirectoryPath: screenshotSaveDirectoryPath,
            selectedModelID: selectedModelID)
        if let data = try? JSONEncoder().encode(snapshot) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }
}

private struct AppSettingsSnapshot: Codable {
    var bindings: [HotKeyBinding]
    var dictationActivation: ShortcutActivation?
    var holdThresholdMs: Int?
    var localeIdentifier: String
    var autoPasteOnStop: Bool
    var muteOtherAudio: Bool?
    var clipboardMaxEntries: Int
    var clipboardPollInterval: Double
    var launchAtLogin: Bool?
    var screenshotSaveDirectoryPath: String?
    var selectedModelID: String?
}
