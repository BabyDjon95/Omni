import SwiftUI
import AppKit
import QuartzCore

/// Ice — дизайн-система Omni.
/// Тёмный ледяной градиент, один холодный акцент, стекло только на плавающих слоях.
enum Design {
    // MARK: - Палитра

    static func nsColor(_ hex: String, alpha: CGFloat = 1) -> NSColor {
        let h = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        var value: UInt64 = 0
        Scanner(string: h).scanHexInt64(&value)
        let r = CGFloat((value >> 16) & 0xFF) / 255
        let g = CGFloat((value >> 8) & 0xFF) / 255
        let b = CGFloat(value & 0xFF) / 255
        return NSColor(srgbRed: r, green: g, blue: b, alpha: alpha)
    }

    static func color(_ hex: String, alpha: CGFloat = 1) -> Color {
        Color(nsColor: nsColor(hex, alpha: alpha))
    }

    // Тёмная основа: чистый чёрный/графит без синего.
    static let ink = color("050505")
    static let sidebar = color("080808")
    static let panel = color("0E0E0E")
    static let raised = color("161616")
    static let raisedStrong = color("1F1F1F")
    static let raised2 = color("222222")
    static let detail = color("0A0A0A")

    // Текст
    static let textPrimary = color("F2F2F2")
    static let textMuted = color("A8A8A8")
    static let textFaint = color("6E6E6E")

    // Границы и стекло
    static let hairline = Color.white.opacity(0.08)
    static let hairlineStrong = Color.white.opacity(0.14)
    static let glassStroke = Color.white.opacity(0.14)

    // Акценты: только белый, серый и серебро.
    static let ice = color("F2F2F2")
    static let soft = color("9C9C9C")
    static let signal = ice
    static let mint = soft
    static let sky = soft
    static let amber = color("BDBDBD")
    static let danger = color("D8D8D8")

    /// Текст на акцентной кнопке — тёмный, контраст выше.
    static let signalInk = color("080808")
    static let accent = signal

    // NSColor-варианты для AppKit-рисования (аннотации скриншота).
    static let nsSignal = nsColor("F2F2F2")
    static let nsSky = nsColor("9C9C9C")
    static let nsMint = nsColor("9C9C9C")
    static let nsAmber = nsColor("BDBDBD")
    static let nsInk = nsColor("050505")
    static let nsText = nsColor("F2F2F2")

    // MARK: - Градиенты

    static let backgroundGradient = LinearGradient(
        colors: [color("050505"), color("111111"), color("1E1E1E")],
        startPoint: .top, endPoint: .bottom)

    static let sidebarGradient = LinearGradient(
        colors: [color("080808"), color("161616")],
        startPoint: .top, endPoint: .bottom)

    static let detailGradient = LinearGradient(
        colors: [color("060606"), color("0C0C0C"), color("1B1B1B")],
        startPoint: .top, endPoint: .bottom)

    static let highlightFill = Color.white.opacity(0.10)
    static let highlightFillSoft = Color.white.opacity(0.06)

    /// Плавное появление окна в стиле popover: лёгкое масштабирование,
    /// подъём на несколько пикселей и fade-in без резкого рывка.
    @MainActor
    static func animateWindowIn(_ window: NSWindow,
                                to targetFrame: NSRect,
                                activateApp: Bool = false,
                                duration: TimeInterval = 0.28) {
        // Анимируем слой содержимого, а не frame окна: перерисовка SwiftUI
        // на каждом кадре frame-анимации и давала рывки. Масштаб + opacity
        // на слое идут через Core Animation так же плавно, как у NSPopover.
        window.setFrame(targetFrame, display: false)
        window.alphaValue = 1
        let content = window.contentView
        content?.wantsLayer = true
        content?.layoutSubtreeIfNeeded()
        let layer = content?.layer
        if let layer {
            let bounds = layer.bounds
            let scale: CGFloat = 0.96
            let anchor = layer.anchorPoint
            let center = CGPoint(x: bounds.midX, y: bounds.midY)
            let anchorPoint = CGPoint(x: anchor.x * bounds.width,
                                      y: anchor.y * bounds.height)
            let tx = (1 - scale) * (center.x - anchorPoint.x)
            let ty = (1 - scale) * (center.y - anchorPoint.y)
            let start = CATransform3DTranslate(
                CATransform3DMakeScale(scale, scale, 1), tx, ty, 0)
            layer.opacity = 0
            layer.transform = start
        } else {
            window.alphaValue = 0
        }

        window.makeKeyAndOrderFront(nil)
        if activateApp {
            NSApp.activate(ignoringOtherApps: true)
        }
        DispatchQueue.main.async {
            if activateApp {
                window.makeKey()
            }
            if let layer = content?.layer {
                CATransaction.begin()
                CATransaction.setAnimationDuration(duration)
                CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(
                    controlPoints: 0.2, 0.9, 0.25, 1.0))
                layer.opacity = 1
                layer.transform = CATransform3DIdentity
                CATransaction.commit()
            } else {
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = duration
                    context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                    window.animator().alphaValue = 1
                }
            }
        }
    }

    // MARK: - Геометрия

    static let radius: CGFloat = 16
    static let padding: CGFloat = 28
    static let gap: CGFloat = 16
    static let iconSize: CGFloat = 32

    // MARK: - Поверхности

    /// Панель контента: плотная поверхность + hairline, без стекла.
    static func card<T: View>(_ content: @escaping () -> T) -> some View {
        content()
            .padding(16)
            .background(RoundedRectangle(cornerRadius: radius).fill(panel))
            .overlay(
                RoundedRectangle(cornerRadius: radius)
                    .stroke(hairline, lineWidth: 0.75))
    }

    /// Стеклянная поверхность для плавающих слоёв: плашка, пикер, тулбар.
    static func glass<T: View>(_ content: @escaping () -> T) -> some View {
        content()
            .padding(16)
            .background(glassBackground(radius: radius))
            .overlay(
                RoundedRectangle(cornerRadius: radius)
                    .stroke(glassStroke, lineWidth: 0.75))
            .shadow(color: .black.opacity(0.28), radius: 14, x: 0, y: 8)
    }

    static func glassBackground(radius: CGFloat = 16) -> some View {
        RoundedRectangle(cornerRadius: radius).fill(Design.panel.opacity(0.96))
    }

    static func gradientBackground() -> some View {
        backgroundGradient.ignoresSafeArea()
    }

    // MARK: - Текст и брендинг

    static func header(title: String, subtitle: String, trailing: AnyView? = nil) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(textPrimary)
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            if let trailing { trailing }
        }
    }

    static func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(textMuted)
    }

    /// Бренд-марк Omni: капсула-кольцо (Pill) в ледяном градиенте.
    static func brandMark(size: CGFloat = 36) -> some View {
        let radius = size * 0.26
        let pillW = size * 0.40
        let pillH = size * 0.66
        let stroke = size * 0.095
        return ZStack {
            RoundedRectangle(cornerRadius: radius)
                .fill(LinearGradient(colors: [color("0A0A0A"), color("1A1A1A")],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(
                    RoundedRectangle(cornerRadius: radius)
                        .stroke(Color.white.opacity(0.16), lineWidth: 0.75))
            RoundedRectangle(cornerRadius: pillW / 2)
                .stroke(
                    LinearGradient(colors: [ice, sky],
                                   startPoint: .top, endPoint: .bottom),
                    lineWidth: stroke)
                .frame(width: pillW, height: pillH)
        }
        .frame(width: size, height: size)
    }

    /// Иконка меню-бара: монохромная капсула-кольцо (template).
    static func menuBarIcon(recording: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            let path = NSBezierPath(roundedRect: NSRect(x: 5, y: 2, width: 8, height: 14),
                                    xRadius: 4, yRadius: 4)
            if recording {
                NSColor.white.setFill()
                path.fill()
            } else {
                NSColor.white.setStroke()
                path.lineWidth = 1.8
                path.stroke()
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    static func iconBadge(_ systemImage: String, tint: Color = .accentColor, size: CGFloat = 32) -> some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.44, weight: .medium))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(raised)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.28))
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.28)
                    .stroke(hairline, lineWidth: 0.75))
    }

    // MARK: - Мелкие элементы

    static func kbd(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .medium, design: .monospaced))
            .foregroundStyle(textPrimary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 6).fill(raised))
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(hairline, lineWidth: 0.75))
    }

    static func chip(_ text: String, icon: String? = nil, tint: Color = .secondary) -> some View {
        HStack(spacing: 5) {
            if let icon { Image(systemName: icon) }
            Text(text)
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(tint)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(tint.opacity(0.14))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    static func banner(_ text: String, icon: String = "exclamationmark.triangle.fill",
                       tint: Color = .orange) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.10))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(tint.opacity(0.24), lineWidth: 0.75))
    }

    // MARK: - Кнопки

    struct PrimaryButtonStyle: ButtonStyle {
        @Environment(\.isEnabled) private var isEnabled
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(textPrimary)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(highlightFill))
                .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.45)
        }
    }

    struct SecondaryButtonStyle: ButtonStyle {
        @Environment(\.isEnabled) private var isEnabled
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(textPrimary)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 10).fill(raised))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(hairline, lineWidth: 0.75))
                .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.45)
        }
    }

    struct GhostButtonStyle: ButtonStyle {
        @Environment(\.isEnabled) private var isEnabled
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(textMuted)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.35)
        }
    }

    struct IconButtonStyle: ButtonStyle {
        @Environment(\.isEnabled) private var isEnabled
        var size: CGFloat = 32
        var tint: Color = Design.textMuted
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .background(
                    RoundedRectangle(cornerRadius: 9)
                        .fill(Design.raised)
                        .overlay(
                            RoundedRectangle(cornerRadius: 9)
                                .stroke(Design.hairline, lineWidth: 0.75)))
                .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.35)
        }
    }
}
