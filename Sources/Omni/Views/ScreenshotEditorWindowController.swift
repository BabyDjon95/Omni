import AppKit
import Combine
import SwiftUI
import QuartzCore

/// Отдельное плавающее окно редактора скриншотов (как у macshot/Snapzy):
/// после захвата открывается поверх всех окон, не внутри главного окна.
private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class ScreenshotEditorWindowController {
    static let shared = ScreenshotEditorWindowController()

    private var window: NSPanel?
    private var transientService: ScreenshotService?
    private var cancellables = Set<AnyCancellable>()

    private init() {
        L10n.shared.$language
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                Task { @MainActor in
                    self?.window?.title = L("Omni — Скриншот")
                }
            }
            .store(in: &cancellables)
    }

    func show(service: ScreenshotService, settings: AppSettings) {
        transientService = nil
        present(service: service, settings: settings)
    }

    /// Открыть редактор с изображением из буфера обмена.
    func show(image: NSImage, settings: AppSettings) {
        let service = ScreenshotService()
        service.capturedImage = image
        transientService = service
        present(service: service, settings: settings)
    }

    private func present(service: ScreenshotService, settings: AppSettings) {
        if window == nil {
            // nonactivatingPanel позволяет окну стать key-окном и принимать
            // ввод, не активируя приложение и не переключая Space на рабочий
            // стол, где живёт главное окно Omni.
            let w = NSPanel(
                contentRect: NSRect(x: 0, y: 0, width: 1000, height: 720),
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .nonactivatingPanel],
                backing: .buffered, defer: false)
            w.title = L("Omni — Скриншот")
            w.backgroundColor = Design.nsInk
            w.titlebarSeparatorStyle = .none
            w.isReleasedWhenClosed = false
            // Обычный уровень: при переключении на другое приложение
            // редактор уходит за него, а не висит поверх всех окон.
            w.level = .normal
            // canJoinAllSpaces + fullScreenAuxiliary: окно появляется на
            // текущем Space (включая чужой полноэкранный) и поверх него.
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            w.hidesOnDeactivate = false
            w.becomesKeyOnlyIfNeeded = false
            w.isFloatingPanel = false
            w.isMovableByWindowBackground = false
            w.minSize = NSSize(width: 760, height: 560)
            window = w
        }
        guard let window else { return }
        let view = ScreenshotEditorView(
            service: service,
            settings: settings,
            onClose: { [weak self] in self?.close() })
        window.contentView = FirstMouseHostingView(rootView: view)
        sizeWindow(window, imageSize: service.capturedImage?.size)
        Design.animateWindowIn(window, to: window.frame, activateApp: false)
        window.makeKey()
        DispatchQueue.main.async {
            window.makeKey()
        }
    }

    func close() {
        guard let window, window.isVisible else { return }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.14
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            window.animator().alphaValue = 0
        }, completionHandler: {
            Task { @MainActor in window.orderOut(nil) }
        })
    }

    var isVisible: Bool { window?.isVisible ?? false }

    private func sizeWindow(_ window: NSWindow, imageSize: NSSize?) {
        // Если окно уже открыто — не трогаем размер (пользователь мог его изменить).
        if window.isVisible { return }
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? .zero
        let targetWidth = min(1040, max(780, visible.width * 0.72))
        var aspect: CGFloat = 1.6
        if let imageSize, imageSize.height > 0 {
            aspect = imageSize.width / imageSize.height
        }
        aspect = min(max(aspect, 0.6), 2.6)
        let imageHeight = targetWidth / aspect
        let totalHeight = min(visible.height * 0.92, max(560, imageHeight + 150))
        let x = visible.midX - targetWidth / 2
        let y = visible.midY - totalHeight / 2
        window.setFrame(NSRect(x: x, y: y, width: targetWidth, height: totalHeight), display: true)
    }
}
