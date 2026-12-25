import AppKit
import Combine
import SwiftUI

/// Одно постоянное окно мастера настройки: не даёт открыть несколько
/// копий при запуске из главного окна, настроек и меню-бара.
@MainActor
final class OnboardingWindowController {
    static let shared = OnboardingWindowController()

    private var window: NSWindow?
    private var cancellables = Set<AnyCancellable>()

    private init() {
        L10n.shared.$language
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                Task { @MainActor in
                    self?.window?.title = L("Omni — Мастер настройки")
                }
            }
            .store(in: &cancellables)
    }

    func show(settings: AppSettings,
              dictation: DictationEngine,
              screenshots: ScreenshotService,
              onDone: @escaping () -> Void) {
        if let window, window.isVisible {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }
        let view = OnboardingView(
            settings: settings,
            dictation: dictation,
            screenshots: screenshots,
            onDone: { [weak self] in
                self?.close()
                onDone()
            })
        let hosting = NSHostingView(rootView: view)
        let w: NSWindow
        if let existing = window {
            w = existing
        } else {
            let created = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 660, height: 620),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false)
            created.title = L("Omni — Мастер настройки")
            created.titlebarAppearsTransparent = true
            created.titleVisibility = .hidden
            created.backgroundColor = Design.nsInk
            created.isReleasedWhenClosed = false
            created.center()
            window = created
            w = created
        }
        w.contentView = hosting
        w.setContentSize(NSSize(width: 660, height: 620))
        w.center()
        Design.animateWindowIn(w, to: w.frame, activateApp: true)
    }

    func close() {
        window?.orderOut(nil)
    }

    var isVisible: Bool { window?.isVisible ?? false }
}
