import AppKit
import ApplicationServices

/// Контекст активного поля ввода, прочитанный через Accessibility API.
/// Нужен для двух вещей:
/// 1. Вставка текста напрямую в поле (AXSelectedText) вместо синтеза ⌘V.
/// 2. Понимание, с какой позиции начата диктовка: если поле пустое или
///    предыдущий символ — конец предложения, первая буква становится заглавной.
@MainActor
final class ActiveFieldService {
    static let shared = ActiveFieldService()

    struct Context: Equatable {
        var appName: String
        var bundleIdentifier: String?
        var role: String?
        var before: String
        var after: String
        var selectedText: String
    }

    private init() {}

    // MARK: - AX helpers

    private func focusedElement() -> AXUIElement? {
        guard AXIsProcessTrusted() else { return nil }
        // Сначала system-wide, затем фокус у frontmost-приложения: на части
        // конфигураций macOS system-wide возвращает cannotComplete (-25204),
        // а запрос к PID активного приложения работает.
        let systemWide = AXUIElementCreateSystemWide()
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(
            systemWide, kAXFocusedUIElementAttribute as CFString, &value)
        if status == .success, let value,
           CFGetTypeID(value) == AXUIElementGetTypeID() {
            return (value as! AXUIElement)
        }
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        var appValue: CFTypeRef?
        let appStatus = AXUIElementCopyAttributeValue(
            appElement, kAXFocusedUIElementAttribute as CFString, &appValue)
        guard appStatus == .success, let appValue,
              CFGetTypeID(appValue) == AXUIElementGetTypeID() else { return nil }
        return (appValue as! AXUIElement)
    }

    private func copyString(_ element: AXUIElement, _ attribute: CFString) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &value) == .success else { return nil }
        return value as? String
    }

    private func copyRange(_ element: AXUIElement) -> NSRange? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            element, kAXSelectedTextRangeAttribute as CFString, &value) == .success,
            let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        let axValue = value as! AXValue
        var range = CFRange()
        guard AXValueGetValue(axValue, .cfRange, &range) else { return nil }
        return NSRange(location: max(0, range.location), length: max(0, range.length))
    }

    private func isSecure(_ element: AXUIElement) -> Bool {
        let role = copyString(element, kAXRoleAttribute as CFString) ?? ""
        let subrole = copyString(element, kAXSubroleAttribute as CFString) ?? ""
        return role == "AXSecureTextField" || subrole == "AXSecureTextField"
    }

    // MARK: - Public API

    /// Показывает системный запрос «Omni хочет управлять компьютером»
    /// (если разрешение ещё не выдано).
    static func requestAccessibilityPrompt() {
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    /// Открывает Системные настройки → Универсальный доступ.
    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Снимок активного поля перед началом диктовки. nil — если нет
    /// Accessibility, поле не текстовое или это защищённое поле пароля.
    func context() -> Context? {
        guard AXIsProcessTrusted(), let element = focusedElement(), !isSecure(element) else {
            return nil
        }
        let app = NSWorkspace.shared.frontmostApplication
        let value = copyString(element, kAXValueAttribute as CFString) ?? ""
        let selected = copyString(element, kAXSelectedTextAttribute as CFString) ?? ""
        let range = copyRange(element) ?? NSRange(location: (value as NSString).length, length: 0)
        let nsValue = value as NSString
        let clamped = NSIntersectionRange(range, NSRange(location: 0, length: nsValue.length))
        let before = nsValue.substring(to: clamped.location)
        let after = nsValue.substring(from: clamped.location + clamped.length)
        return Context(
            appName: app?.localizedName ?? L("Приложение"),
            bundleIdentifier: app?.bundleIdentifier,
            role: copyString(element, kAXRoleAttribute as CFString),
            before: before,
            after: after,
            selectedText: selected)
    }

    /// Вставляет текст прямо в активное поле через AXSelectedText.
    /// Возвращает true, если система применила изменение.
    @discardableResult
    func insert(_ text: String) -> Bool {
        guard !text.isEmpty, AXIsProcessTrusted(),
              let element = focusedElement(), !isSecure(element) else { return false }

        // Основной путь: заменить выделение/вставить в каретку.
        let selectedResult = AXUIElementSetAttributeValue(
            element, kAXSelectedTextAttribute as CFString, text as CFTypeRef)
        if selectedResult == .success { return true }

        // Fallback для полей, где AXSelectedText только для чтения:
        // пересобираем значение вокруг каретки и ставим курсор после текста.
        if let value = copyString(element, kAXValueAttribute as CFString),
           let range = copyRange(element) {
            let nsValue = value as NSString
            let clamped = NSIntersectionRange(range, NSRange(location: 0, length: nsValue.length))
            let updated = nsValue.replacingCharacters(in: clamped, with: text)
            if AXUIElementSetAttributeValue(
                element, kAXValueAttribute as CFString, updated as CFTypeRef) == .success {
                var newRange = CFRange(location: clamped.location + (text as NSString).length, length: 0)
                if let axRange = AXValueCreate(.cfRange, &newRange) {
                    AXUIElementSetAttributeValue(
                        element, kAXSelectedTextRangeAttribute as CFString, axRange)
                }
                return true
            }
        }
        return false
    }

    /// Подгоняет регистр первой буквы под место вставки.
    /// Если поле пустое или перед кареткой конец предложения — заглавная;
    /// если середина предложения — строчная (кроме брендов из словаря).
    static func adjustedCapitalization(_ text: String,
                                       context: Context?,
                                       brands: [String] = []) -> String {
        guard let context, !text.isEmpty, let first = text.first, first.isLetter else {
            return text
        }
        let trimmedBefore = context.before.trimmingCharacters(in: .whitespacesAndNewlines)
        let atSentenceStart: Bool
        if trimmedBefore.isEmpty {
            atSentenceStart = true
        } else if let last = trimmedBefore.last {
            atSentenceStart = ".?!…".contains(last)
        } else {
            atSentenceStart = true
        }
        let firstWord = text.split(whereSeparator: { $0.isWhitespace }).first.map(String.init) ?? ""
        let isBrand = brands.contains { $0.caseInsensitiveCompare(firstWord) == .orderedSame }
        if atSentenceStart {
            return String(first).uppercased() + text.dropFirst()
        }
        if !isBrand {
            return String(first).lowercased() + text.dropFirst()
        }
        return text
    }
}
