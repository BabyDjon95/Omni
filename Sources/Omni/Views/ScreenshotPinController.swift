import SwiftUI
import AppKit

private final class PinnedPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

private struct PinnedScreenshotView: View {
    let image: NSImage
    let onClose: () -> Void
    @ObservedObject private var l10n = L10n.shared
    @State private var hovering = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            if hovering {
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.white, .black.opacity(0.55))
                }
                .buttonStyle(.plain)
                .padding(8)
                .help(L("Закрыть закреплённый скриншот"))
            }
        }
        .background(Color.black.opacity(0.001))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.white.opacity(0.18), lineWidth: 0.75))
        .shadow(color: .black.opacity(0.35), radius: 18, x: 0, y: 10)
        .onHover { hovering = $0 }
        .contextMenu {
            Button(L("Закрыть")) { onClose() }
        }
    }
}

/// Закреплённые скриншоты поверх всех окон (как CleanShot Pin):
/// перетаскиваются за картинку, закрываются крестиком или из контекстного меню.
@MainActor
final class ScreenshotPinController {
    static let shared = ScreenshotPinController()

    private var windows: [PinnedPanel] = []
    private var cascade: CGFloat = 0

    private init() {}

    func pin(_ image: NSImage) {
        guard image.size.width > 0, image.size.height > 0 else { return }
        let screen = NSScreen.main?.visibleFrame ?? NSScreen.main?.frame ?? .zero
        let maxWidth = min(620, screen.width * 0.62)
        let maxHeight = min(480, screen.height * 0.62)
        let scale = min(1, maxWidth / image.size.width, maxHeight / image.size.height)
        let size = NSSize(width: max(120, image.size.width * scale),
                          height: max(80, image.size.height * scale))

        let panel = PinnedPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false

        let hosting = NSHostingView(rootView: PinnedScreenshotView(image: image) { [weak self, weak panel] in
            guard let self, let panel else { return }
            self.close(panel)
        })
        panel.contentView = hosting
        panel.setContentSize(size)

        let offset = cascade
        cascade = (cascade + 28).truncatingRemainder(dividingBy: 140)
        let origin = NSPoint(
            x: screen.midX - size.width / 2 + offset - 60,
            y: screen.midY - size.height / 2 + offset - 40)
        panel.setFrameOrigin(origin)
        panel.makeKeyAndOrderFront(nil)
        windows.append(panel)
    }

    private func close(_ panel: PinnedPanel) {
        windows.removeAll { $0 === panel }
        panel.orderOut(nil)
        panel.close()
    }
}
