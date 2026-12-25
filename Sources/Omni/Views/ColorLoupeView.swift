import SwiftUI
import AppKit

extension NSColor {
    /// HEX-представление в sRGB: #RRGGBB.
    var hexString: String {
        guard let color = usingColorSpace(.sRGB) else { return "#000000" }
        let r = Int(round(min(max(color.redComponent, 0), 1) * 255))
        let g = Int(round(min(max(color.greenComponent, 0), 1) * 255))
        let b = Int(round(min(max(color.blueComponent, 0), 1) * 255))
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}

/// Лупа пипетки: увеличенный фрагмент вокруг курсора, перекрестие и HEX.
struct ColorLoupeView: View {
    let image: NSImage
    let hex: String
    let point: CGPoint
    let containerSize: CGSize

    var body: some View {
        VStack(spacing: 5) {
            ZStack {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.none)
                    .frame(width: 112, height: 112)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                Rectangle()
                    .fill(Color.white.opacity(0.9))
                    .frame(width: 1, height: 26)
                Rectangle()
                    .fill(Color.white.opacity(0.9))
                    .frame(width: 26, height: 1)
                RoundedRectangle(cornerRadius: 2)
                    .stroke(Color.white.opacity(0.95), lineWidth: 1)
                    .frame(width: 12, height: 12)
                RoundedRectangle(cornerRadius: 2)
                    .stroke(Color.black.opacity(0.55), lineWidth: 0.5)
                    .frame(width: 14, height: 14)
            }
            Text(hex)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(Design.textPrimary)
        }
        .padding(7)
        .background(Design.glassBackground(radius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Design.glassStroke, lineWidth: 0.75))
        .shadow(color: .black.opacity(0.32), radius: 12, x: 0, y: 6)
        .position(x: clampedX, y: clampedY)
        .allowsHitTesting(false)
    }

    private var clampedX: CGFloat {
        min(max(78, point.x + 86), max(78, containerSize.width - 78))
    }

    private var clampedY: CGFloat {
        min(max(78, point.y - 86), max(78, containerSize.height - 78))
    }
}
