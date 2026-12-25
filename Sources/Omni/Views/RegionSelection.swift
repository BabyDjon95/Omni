import AppKit

/// Полноэкранный оверлей выделения области: затемнение, перетаскивание,
/// подпись размера. Esc или клик без движения — отмена.
final class RegionSelectionView: NSView {
    var onFinish: ((NSRect) -> Void)?
    var onCancel: (() -> Void)?

    private var startPoint: NSPoint?
    private var currentRect: NSRect = .zero

    override var acceptsFirstResponder: Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func mouseDown(with event: NSEvent) {
        startPoint = convert(event.locationInWindow, from: nil)
        currentRect = .zero
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = startPoint else { return }
        let point = convert(event.locationInWindow, from: nil)
        currentRect = NSRect(
            x: min(start.x, point.x),
            y: min(start.y, point.y),
            width: abs(point.x - start.x),
            height: abs(point.y - start.y))
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        let rect = currentRect
        startPoint = nil
        if rect.width >= 4 && rect.height >= 4 {
            onFinish?(rect)
        } else {
            onCancel?()
        }
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Esc
            onCancel?()
        } else {
            super.keyDown(with: event)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        // Затемнение всего экрана.
        ctx.setFillColor(NSColor.black.withAlphaComponent(0.38).cgColor)
        ctx.fill(bounds)

        guard currentRect.width > 0, currentRect.height > 0 else { return }

        // Вырезаем область выделения — она показывает реальный экран.
        ctx.setBlendMode(.clear)
        ctx.fill(currentRect)
        ctx.setBlendMode(.normal)

        // Рамка.
        ctx.setStrokeColor(NSColor.white.cgColor)
        ctx.setLineWidth(1.5)
        ctx.stroke(currentRect.insetBy(dx: 0.75, dy: 0.75))

        // Подпись размера.
        let label = "\(Int(currentRect.width)) × \(Int(currentRect.height))"
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor.white,
        ]
        let textSize = (label as NSString).size(withAttributes: attrs)
        var origin = NSPoint(x: currentRect.minX, y: currentRect.maxY + 8)
        if origin.y + textSize.height > bounds.maxY {
            origin.y = currentRect.minY - textSize.height - 8
        }
        let bgRect = NSRect(x: origin.x - 6, y: origin.y - 3,
                            width: textSize.width + 12, height: textSize.height + 6)
        ctx.setFillColor(NSColor.black.withAlphaComponent(0.75).cgColor)
        ctx.addPath(CGPath(roundedRect: bgRect, cornerWidth: 5, cornerHeight: 5, transform: nil))
        ctx.fillPath()
        (label as NSString).draw(at: origin, withAttributes: attrs)
    }
}

/// Панель оверлея: может принимать клавиатуру (Esc), не активируя
/// приложение — окно пользователя за оверлеем остаётся видимым.
private final class RegionPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Показывает оверлей выделения области и возвращает прямоугольник
/// в координатах экрана (origin снизу-слева, как у NSView).
@MainActor
final class RegionSelectionController {
    static let shared = RegionSelectionController()

    private var window: NSWindow?
    private var selectionView: RegionSelectionView?
    private var keyMonitor: Any?
    private var completion: ((NSRect, NSScreen) -> Void)?

    private init() {}

    func start(completion: @escaping (NSRect, NSScreen) -> Void) {
        guard window == nil else { return }
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) })
                ?? NSScreen.main ?? NSScreen.screens.first else { return }
        self.completion = completion

        let view = RegionSelectionView(frame: NSRect(origin: .zero, size: screen.frame.size))
        view.onFinish = { [weak self] rect in
            self?.finish(rect: rect, screen: screen)
        }
        view.onCancel = { [weak self] in
            self?.cancel()
        }

        let window = RegionPanel(contentRect: screen.frame,
                                 styleMask: [.borderless, .nonactivatingPanel],
                                 backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = .screenSaver
        window.hasShadow = false
        window.ignoresMouseEvents = false
        window.isFloatingPanel = true
        window.becomesKeyOnlyIfNeeded = false
        window.hidesOnDeactivate = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.contentView = view
        // Не активируем приложение: иначе окно Omni выйдет вперёд
        // и перекроет то, что пользователь хочет снять.
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(view)
        window.orderFrontRegardless()
        NSCursor.crosshair.push()

        self.window = window
        self.selectionView = view
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.window != nil else { return event }
            if event.keyCode == 53 {
                self.cancel()
                return nil
            }
            return event
        }
    }

    private func finish(rect: NSRect, screen: NSScreen) {
        cleanup()
        let callback = completion
        completion = nil
        callback?(rect, screen)
    }

    private func cancel() {
        cleanup()
        completion = nil
    }

    private func cleanup() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        if window != nil {
            NSCursor.pop()
        }
        window?.orderOut(nil)
        window = nil
        selectionView = nil
    }
}
