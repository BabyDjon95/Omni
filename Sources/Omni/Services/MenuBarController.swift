import AppKit
import SwiftUI
import Combine
import QuartzCore

/// Иконка в строке меню с popover-пультом: диктовка, скриншоты, буфер,
/// палитра, последние расшифровки и быстрый переход в настройки.
@MainActor
final class MenuBarController: NSObject {
    static let shared = MenuBarController()

    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var engine: DictationEngine?
    private var clipboard: ClipboardManager?
    private var settings: AppSettings?
    private var cancellables = Set<AnyCancellable>()
    private var globalClickMonitor: Any?
    private var localClickMonitor: Any?
    private var anchorWindow: NSWindow?
    private var temporarilyHiddenMainWindow: NSWindow?
    private var resignObserver: NSObjectProtocol?

    var onOpenWindow: (() -> Void)?
    var onOpenOnboarding: (() -> Void)?
    var onOpenPalette: (() -> Void)?
    var onScreenshotRegion: (() -> Void)?
    var onScreenshotFull: (() -> Void)?

    private override init() { super.init() }

    func configure(engine: DictationEngine,
                   clipboard: ClipboardManager,
                   settings: AppSettings) {
        self.engine = engine
        self.clipboard = clipboard
        self.settings = settings
        if statusItem == nil {
            setupStatusItem()
        }
        if resignObserver == nil {
            resignObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didResignActiveNotification,
                object: nil,
                queue: .main) { [weak self] _ in
                    Task { @MainActor in self?.restoreHiddenMainWindowIfNeeded() }
                }
        }
        observeRecording()
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = Design.menuBarIcon(recording: false)
            button.target = self
            button.action = #selector(togglePopover)
            // Левый клик открывает popover, правый — контекстное меню.
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        statusItem = item
    }

    private func observeRecording() {
        cancellables.removeAll()
        guard let engine else { return }
        engine.$isRecording
            .receive(on: RunLoop.main)
            .sink { [weak self] recording in
                self?.updateIcon(recording)
            }
            .store(in: &cancellables)
    }

    private func updateIcon(_ recording: Bool) {
        statusItem?.button?.image = Design.menuBarIcon(recording: recording)
    }

    @objc private func togglePopover() {
        let eventType = NSApp.currentEvent?.type
        if eventType == .rightMouseUp || eventType == .rightMouseDown {
            guard let button = statusItem?.button else { return }
            showContextMenu(from: button)
            return
        }
        CommandPaletteController.shared.hide()
        ClipboardPickerController.shared.hide()
        if let popover,
           let window = popover.contentViewController?.view.window,
           window.isVisible, window.isOnActiveSpace {
            closePopover()
            return
        }
        closePopover()
        showPopover()
    }

    // MARK: - Контекстное меню по правому клику

    private func showContextMenu(from sender: NSStatusBarButton) {
        CommandPaletteController.shared.hide()
        ClipboardPickerController.shared.hide()
        closePopover()

        let menu = NSMenu()
        menu.autoenablesItems = false
        let dictationTitle = (engine?.isRecording ?? false)
            ? L("Остановить диктовку")
            : L("Начать диктовку")
        menu.addItem(menuItem(dictationTitle, #selector(ctxToggleDictation)))
        menu.addItem(.separator())
        menu.addItem(menuItem(L("Скриншот области"), #selector(ctxScreenshotRegion)))
        menu.addItem(menuItem(L("Скриншот всего экрана"), #selector(ctxScreenshotFull)))
        menu.addItem(menuItem(L("Буфер"), #selector(ctxOpenClipboard)))
        menu.addItem(menuItem(L("Командная палитра"), #selector(ctxOpenPalette)))
        menu.addItem(.separator())
        menu.addItem(menuItem(L("Окно"), #selector(ctxOpenWindow)))
        menu.addItem(menuItem(L("Настройки"), #selector(ctxOpenSettings)))
        menu.addItem(menuItem(L("Мастер"), #selector(ctxOpenOnboarding)))
        menu.addItem(.separator())
        menu.addItem(menuItem(L("Выйти из Omni"), #selector(ctxQuit)))
        menu.popUp(positioning: nil,
                   at: NSPoint(x: 0, y: sender.bounds.height + 4),
                   in: sender)
    }

    private func menuItem(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    @objc private func ctxToggleDictation() {
        guard let engine else { return }
        DictationOverlayController.shared.show(engine: engine)
        engine.handleHotKeyPress()
    }

    @objc private func ctxScreenshotRegion() {
        onScreenshotRegion?()
    }

    @objc private func ctxScreenshotFull() {
        onScreenshotFull?()
    }

    @objc private func ctxOpenClipboard() {
        NavigationStore.shared.selection = .clipboard
        onOpenWindow?()
    }

    @objc private func ctxOpenPalette() {
        onOpenPalette?()
    }

    @objc private func ctxOpenWindow() {
        onOpenWindow?()
    }

    @objc private func ctxOpenSettings() {
        showSettingsInPopover()
    }

    @objc private func ctxOpenOnboarding() {
        onOpenOnboarding?()
    }

    @objc private func ctxQuit() {
        NSApp.terminate(nil)
    }

    private func showPopover() {
        guard let engine, let clipboard, let settings else { return }
        let view = MenuBarPopoverView(
            engine: engine, clipboard: clipboard, settings: settings,
            actions: makeActions(engine: engine, clipboard: clipboard, settings: settings))
        let hosting = NSHostingController(rootView: view)
        presentPopover(hosting: hosting, size: menuPopoverSize(hosting))
    }

    private func presentPopover<Content: View>(hosting: NSHostingController<Content>,
                                               size: NSSize) {
        guard let button = statusItem?.button else { return }
        removeOutsideClickMonitors()
        let popover: NSPopover
        if let existing = self.popover {
            popover = existing
        } else {
            let created = NSPopover()
            created.behavior = .transient
            created.animates = true
            self.popover = created
            popover = created
        }
        // Закрываем без анимации, чтобы сбросить внутреннее состояние NSPopover,
        // затем показываем заново: AppKit проиграет нативную popover-анимацию
        // от иконки, а не просто подменит содержимое кадром.
        // isShown бывает false у видимого popover при неактивном приложении,
        // поэтому ориентируемся на реальную видимость окна.
        let previousWindow = popover.contentViewController?.view.window
        let wasVisible = previousWindow?.isVisible == true
        let previousFrame = wasVisible ? previousWindow?.frame : nil
        if !wasVisible {
            hideMainWindowIfNeeded()
        }
        if wasVisible {
            let wasAnimating = popover.animates
            popover.animates = false
            popover.close()
            popover.animates = wasAnimating
            popover.contentViewController?.view.window?.orderOut(nil)
        }
        popover.contentViewController = hosting
        popover.contentSize = size
        let showPopover = { [weak self, weak popover] in
            guard let self, let popover, self.popover === popover else { return }
            if let previousFrame {
                // Прозрачный 1×1 якорь в верхнем центре предыдущей плашки.
                // В fullscreen status item скрыт, и show(relativeTo: button)
                // уезжает в (0,-40); якорь даёт нативную анимацию сверху вниз
                // из правильной точки и в обычном, и в полноэкранном режиме.
                self.anchorWindow?.orderOut(nil)
                let anchor = self.makeAnchorWindow(for: previousFrame)
                self.anchorWindow = anchor
                let anchorView = anchor.contentView!
                popover.show(relativeTo: anchorView.bounds, of: anchorView, preferredEdge: .minY)
            } else {
                popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            }
            // Popover должен появляться поверх полноэкранных приложений на их Space,
            // не активируя основное окно и не переключая рабочий стол.
            let popoverWindow = popover.contentViewController?.view.window
            popoverWindow?.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            popoverWindow?.level = .popUpMenu
            self.installOutsideClickMonitors()
        }
        if wasVisible {
            DispatchQueue.main.async(execute: showPopover)
        } else {
            showPopover()
        }
    }

    private func installOutsideClickMonitors() {
        removeOutsideClickMonitors()
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                Task { @MainActor in self?.closeIfClickOutsidePopover() }
            }
        localClickMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
                Task { @MainActor in self?.closeIfClickOutsidePopover() }
                return event
            }
    }

    private func removeOutsideClickMonitors() {
        if let globalClickMonitor {
            NSEvent.removeMonitor(globalClickMonitor)
            self.globalClickMonitor = nil
        }
        if let localClickMonitor {
            NSEvent.removeMonitor(localClickMonitor)
            self.localClickMonitor = nil
        }
    }

    private func closeIfClickOutsidePopover() {
        guard let window = popover?.contentViewController?.view.window,
              window.isVisible else { return }
        let mouse = NSEvent.mouseLocation
        if window.frame.contains(mouse) { return }
        if let button = statusItem?.button, let buttonWindow = button.window {
            let rect = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
            if rect.contains(mouse) { return }
        }
        closePopover()
    }

    private func hideMainWindowIfNeeded() {
        guard temporarilyHiddenMainWindow == nil,
              let main = NSApp.windows.first(where: { $0.title == "Omni" }),
              main.isVisible,
              !main.isOnActiveSpace else { return }
        // Если пользователь в полноэкранном чужом приложении, активация Omni
        // из-за клика по кнопке внутри popover переключила бы Space на рабочий
        // стол с главным окном. Прячем его на время popover и возвращаем при закрытии.
        temporarilyHiddenMainWindow = main
        main.orderOut(nil)
    }

    private func makeAnchorWindow(for previousFrame: NSRect) -> NSWindow {
        let panel = NSPanel(
            contentRect: NSRect(x: previousFrame.midX - 0.5,
                                y: previousFrame.maxY,
                                width: 1, height: 1),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isMovable = false
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isReleasedWhenClosed = false
        panel.orderFrontRegardless()
        return panel
    }

    private func makeActions(engine: DictationEngine,
                             clipboard: ClipboardManager,
                             settings: AppSettings) -> MenuBarActions {
        MenuBarActions(
            toggleDictation: { [weak self] in
                self?.closePopover()
                DictationOverlayController.shared.show(engine: engine)
                engine.handleHotKeyPress()
            },
            screenshotRegion: { [weak self] in
                self?.closePopover()
                self?.onScreenshotRegion?()
            },
            screenshotFull: { [weak self] in
                self?.closePopover()
                self?.onScreenshotFull?()
            },
            openClipboard: { [weak self] in
                self?.showClipboardInPopover()
            },
            openPalette: { [weak self] in
                self?.onOpenPalette?()
                self?.closePopover()
            },
            openWindow: { [weak self] in
                self?.closePopover()
                self?.onOpenWindow?()
            },
            openSettings: { [weak self] in
                self?.showSettingsInPopover()
            },
            openOnboarding: { [weak self] in
                self?.closePopover()
                self?.onOpenOnboarding?()
            },
            quit: { NSApp.terminate(nil) })
    }

    private func showClipboardInPopover() {
        guard let clipboard else { return }
        let view = MenuBarClipboardView(manager: clipboard) { [weak self] in
            self?.showPopover()
        }
        presentPopover(
            hosting: NSHostingController(rootView: view),
            size: NSSize(width: 920, height: 700))
    }

    private func showSettingsInPopover() {
        guard let engine, let settings else { return }
        let view = MenuBarSettingsView(
            settings: settings,
            glossary: engine.glossary,
            engine: engine) { [weak self] in
                self?.showPopover()
            }
        presentPopover(
            hosting: NSHostingController(rootView: view),
            size: NSSize(width: 660, height: 700))
    }

    private func menuPopoverSize(_ hosting: NSHostingController<MenuBarPopoverView>) -> NSSize {
        let fit = hosting.sizeThatFits(in: CGSize(width: 320, height: 900))
        return NSSize(width: 320, height: max(280, ceil(fit.height)))
    }

    private func closePopover() {
        removeOutsideClickMonitors()
        anchorWindow?.orderOut(nil)
        anchorWindow = nil
        if let popover {
            let wasAnimating = popover.animates
            popover.animates = false
            popover.close()
            popover.animates = wasAnimating
        }
        if let hidden = temporarilyHiddenMainWindow {
            if NSApp.isActive && !hidden.isOnActiveSpace {
                // Закрытие на fullscreen-Space: сначала возвращаем фокус
                // полноэкранному приложению, а главное окно показываем после
                // resignActive, иначе macOS переключит Space на рабочий стол.
                NSApp.deactivate()
            } else {
                restoreHiddenMainWindowIfNeeded()
            }
        }
    }

    private func restoreHiddenMainWindowIfNeeded() {
        guard let hidden = temporarilyHiddenMainWindow else { return }
        temporarilyHiddenMainWindow = nil
        hidden.orderFront(nil)
    }
}
