import AppKit
import ApplicationServices

/// Общие операции вставки: копирование в буфер и синтез ⌘V.
/// Синтез требует разрешения Accessibility; без него текст остаётся в буфере.
@MainActor
enum PasteHelper {
    static func copy(_ text: String) {
        guard !text.isEmpty else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    /// Вставляет текст в активное поле: сохраняет текущий буфер, пишет текст,
    /// шлёт ⌘V и восстанавливает буфер через 0.3 с (если restoreClipboard).
    /// Приложения-терминалы: у них AX-поле — это экран/скрытый ввод, а не
    /// текстовое поле, поэтому вставка идёт только через ⌘V.
    private static let terminalBundleIDs: Set<String> = [
        "com.apple.Terminal",
        "com.googlecode.iterm2",
        "so.stencil.tern",
        "dev.warp.Warp-Stable",
        "dev.warp.Warp",
        "net.kovidgoyal.kitty",
        "org.alacritty",
        "com.mitchellh.ghostty",
        "com.github.wez.wezterm",
        "co.zeit.hyper",
        "com.microsoft.VSCode",
        "com.todesktop.230313mzl4w4u92",
    ]

    static func isTerminalFrontmost() -> Bool {
        guard let id = NSWorkspace.shared.frontmostApplication?.bundleIdentifier else { return false }
        return terminalBundleIDs.contains(id) || id.lowercased().contains("terminal")
    }

    static func paste(_ text: String, restoreClipboard: Bool = true,
                      context: ActiveFieldService.Context? = nil) {
        guard !text.isEmpty else { return }
        // Без Accessibility синтез ⌘V macOS молча блокирует — буфер не
        // трогаем, чтобы текст остался в нём для ручной вставки.
        guard AXIsProcessTrusted() else {
            copy(text)
            return
        }
        // Прямая вставка через Accessibility API: не шлёт ⌘V, работает
        // даже там, где синтез ввода ограничен. В терминалах AX-вставка
        // опасна (можно перезаписать экран/скрытый textarea) — идём в ⌘V.
        if !isTerminalFrontmost(), ActiveFieldService.shared.insert(text) {
            return
        }
        let pasteboard = NSPasteboard.general
        let savedItems = snapshot(pasteboard)
        let savedString = pasteboard.string(forType: .string)
        let pasteDelay: TimeInterval = isTerminalFrontmost() ? 0.18 : 0.12

        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        sendCommandV(delay: pasteDelay)

        if restoreClipboard {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                if !savedItems.isEmpty {
                    pasteboard.clearContents()
                    pasteboard.writeObjects(savedItems)
                } else if let savedString, !savedString.isEmpty {
                    pasteboard.clearContents()
                    pasteboard.setString(savedString, forType: .string)
                }
            }
        }
    }

    /// Снимок содержимого буфера: NSPasteboardItem не копируется через
    /// copy(), поэтому переносим все типы/данные в новые items.
    static func snapshot(_ pasteboard: NSPasteboard) -> [NSPasteboardItem] {
        (pasteboard.pasteboardItems ?? []).compactMap { item in
            let copy = NSPasteboardItem()
            var hasData = false
            for type in item.types {
                if let data = item.data(forType: type) {
                    copy.setData(data, forType: type)
                    hasData = true
                }
            }
            return hasData ? copy : nil
        }
    }

    /// Синтезирует ⌘V в активное приложение. Задержка нужна, чтобы
    /// закрылся пикер/оверлей и фокус вернулся в предыдущее приложение.
    static func sendCommandV(delay: TimeInterval = 0.12) {
        guard AXIsProcessTrusted() else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            guard let source = CGEventSource(stateID: .combinedSessionState) else { return }
            let down = CGEvent(keyboardEventSource: source, virtualKey: 9, keyDown: true)
            down?.flags = .maskCommand
            let up = CGEvent(keyboardEventSource: source, virtualKey: 9, keyDown: false)
            up?.flags = .maskCommand
            down?.post(tap: .cghidEventTap)
            up?.post(tap: .cghidEventTap)
        }
    }
}
