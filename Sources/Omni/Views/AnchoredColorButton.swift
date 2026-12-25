import SwiftUI
import AppKit

/// Управляет общей системной панелью цвета: открывает её рядом с кнопкой,
/// а не в левом углу экрана, и закрывает по запросу редактора.
@MainActor
final class ColorPanelController {
    static let shared = ColorPanelController()

    private let panel = NSColorPanel.shared
    private var observer: NSObjectProtocol?
    private var onChange: ((NSColor) -> Void)?
    private var globalClickMonitor: Any?
    private var localClickMonitor: Any?

    private init() {
        panel.isContinuous = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        // Не активировать Omni при клике по палитре: иначе в fullscreen
        // macOS может переключить Space на рабочий стол.
        panel.styleMask.insert(.nonactivatingPanel)
        panel.becomesKeyOnlyIfNeeded = false
    }

    func open(color: NSColor,
              near anchor: NSRect,
              preferTrailing: Bool = false,
              onChange: @escaping (NSColor) -> Void) {
        self.onChange = onChange
        if let observer {
            NotificationCenter.default.removeObserver(observer)
            self.observer = nil
        }
        panel.isContinuous = true
        panel.color = color
        observer = NotificationCenter.default.addObserver(
            forName: NSColorPanel.colorDidChangeNotification,
            object: panel,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.onChange?(self.panel.color)
            }
        }
        position(near: anchor, preferTrailing: preferTrailing)
        panel.orderFrontRegardless()
        installClickMonitors()
    }

    func close() {
        removeClickMonitors()
        if let observer {
            NotificationCenter.default.removeObserver(observer)
            self.observer = nil
        }
        onChange = nil
        panel.orderOut(nil)
    }

    private func installClickMonitors() {
        removeClickMonitors()
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                Task { @MainActor in self?.closeIfClickOutsidePanel() }
            }
        localClickMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
                Task { @MainActor in self?.closeIfClickOutsidePanel() }
                return event
            }
    }

    private func removeClickMonitors() {
        if let globalClickMonitor {
            NSEvent.removeMonitor(globalClickMonitor)
            self.globalClickMonitor = nil
        }
        if let localClickMonitor {
            NSEvent.removeMonitor(localClickMonitor)
            self.localClickMonitor = nil
        }
    }

    private func closeIfClickOutsidePanel() {
        guard panel.isVisible else {
            removeClickMonitors()
            return
        }
        let mouse = NSEvent.mouseLocation
        if panel.frame.contains(mouse) { return }
        close()
    }

    var isVisible: Bool { panel.isVisible }

    private func position(near anchor: NSRect, preferTrailing: Bool) {
        let screen = NSScreen.screens.first(where: { $0.frame.contains(anchor.origin) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? .zero
        guard visible.width > 0, visible.height > 0 else { return }

        var frame = panel.frame
        let gap: CGFloat = 8
        let margin: CGFloat = 8

        if preferTrailing {
            var x = anchor.maxX + gap
            if x + frame.width > visible.maxX - margin {
                x = anchor.minX - gap - frame.width
            }
            var y = anchor.maxY - frame.height
            x = min(max(x, visible.minX + margin), visible.maxX - frame.width - margin)
            y = min(max(y, visible.minY + margin), visible.maxY - frame.height - margin)
            frame.origin = CGPoint(x: x, y: y)
        } else {
            var x = anchor.midX - frame.width / 2
            var y = anchor.minY - gap - frame.height
            if y < visible.minY + margin {
                y = anchor.maxY + gap
            }
            x = min(max(x, visible.minX + margin), visible.maxX - frame.width - margin)
            y = min(max(y, visible.minY + margin), visible.maxY - frame.height - margin)
            frame.origin = CGPoint(x: x, y: y)
        }
        panel.setFrame(frame, display: true)
    }
}

/// Свотч цвета, открывающий системную палитру рядом с кнопкой.
struct AnchoredColorButton: View {
    @Binding var color: NSColor
    var width: CGFloat = 44
    var height: CGFloat = 22
    var preferTrailing: Bool = false
    var help: String = L("Цвет")

    var body: some View {
        ColorSwatchRepresentable(color: color,
                                 width: width,
                                 height: height,
                                 preferTrailing: preferTrailing,
                                 help: help) { newColor in
            color = newColor
        }
        .frame(width: width, height: height)
    }
}

private struct ColorSwatchRepresentable: NSViewRepresentable {
    var color: NSColor
    var width: CGFloat
    var height: CGFloat
    var preferTrailing: Bool
    var help: String
    var onColorChange: (NSColor) -> Void

    func makeNSView(context: Context) -> ColorSwatchNSView {
        let view = ColorSwatchNSView()
        view.color = color
        view.preferTrailing = preferTrailing
        view.toolTip = help
        view.onColorChange = onColorChange
        return view
    }

    func updateNSView(_ nsView: ColorSwatchNSView, context: Context) {
        if !nsView.color.isEqual(color) {
            nsView.color = color
        }
        nsView.preferTrailing = preferTrailing
        nsView.toolTip = help
        nsView.onColorChange = onColorChange
    }
}

private final class ColorSwatchNSView: NSView {
    var color: NSColor = .white {
        didSet { needsDisplay = true }
    }
    var preferTrailing: Bool = false
    var onColorChange: ((NSColor) -> Void)?

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let inset = bounds.insetBy(dx: 1, dy: 1)
        let path = NSBezierPath(roundedRect: inset, xRadius: 6, yRadius: 6)
        color.setFill()
        path.fill()
        NSColor.white.withAlphaComponent(0.38).setStroke()
        path.lineWidth = 1
        path.stroke()
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        let anchor = window.convertToScreen(convert(bounds, to: nil))
        // Держим замыкание обновления состояния отдельно от свотча:
        // поповер заливки может закрыться при клике по NSColorPanel,
        // но выбранный цвет всё равно должен дойти до @State.
        let handler = onColorChange
        ColorPanelController.shared.open(color: color,
                                         near: anchor,
                                         preferTrailing: preferTrailing) { [weak self] newColor in
            self?.color = newColor
            handler?(newColor)
        }
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }
}
