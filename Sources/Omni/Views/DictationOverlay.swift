import SwiftUI
import AppKit

/// Компактная плашка диктовки по образцу Handy: pill снизу по центру
/// экрана — точка слева, волна уровня микрофона, таймер и крестик отмены.
/// Без текста и кнопок копирования: текст виден на вкладке «Диктовка».
struct DictationOverlayView: View {
    @ObservedObject var engine: DictationEngine
    @ObservedObject private var l10n = L10n.shared
    let onCancel: () -> Void

    @State private var elapsed: TimeInterval = 0
    private let timer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(spacing: 12) {
            Design.brandMark(size: 28)

            WaveformCanvas(level: engine.micLevel, isRecording: engine.isRecording)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            if engine.isRecording {
                Text(formattedElapsed)
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(Design.textPrimary)
                    .monospacedDigit()
            }

            Button(action: onCancel) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Design.textMuted)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(Color.white.opacity(0.06)))
                    .overlay(Circle().stroke(Design.glassStroke, lineWidth: 0.75))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(L("Отменить запись"))
        }
        .padding(.horizontal, 16)
        .frame(width: 360, height: 64)
        .background(Design.glassBackground(radius: 26))
        .clipShape(Capsule())
        .shadow(color: .black.opacity(0.28), radius: 14, x: 0, y: 6)
        .onReceive(timer) { _ in
            if let startedAt = engine.startedAt, engine.isRecording {
                elapsed = Date().timeIntervalSince(startedAt)
            } else if !engine.isRecording {
                elapsed = 0
            }
        }
    }

    private var formattedElapsed: String {
        let total = Int(elapsed)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

/// Волна уровня микрофона на Canvas: бары заполняют всю ширину плашки
/// (между точкой и таймером/крестиком), высота — RMS с сглаживанием.
/// При тишине — низкая «дыхание»-анимация, чтобы было видно, что идёт запись.
struct WaveformCanvas: View {
    let level: Float
    let isRecording: Bool

    @State private var smoothed: Float = 0

    var body: some View {
        // Читаем состояние прямо в body, чтобы Canvas гарантированно
        // перерисовывался при каждом изменении smoothed/recording.
        let currentLevel = smoothed
        let recording = isRecording
        Canvas { canvasContext, size in
            let barWidth: CGFloat = 4
            let gap: CGFloat = 3
            let step = barWidth + gap
            let count = max(1, Int((size.width + gap) / step))
            let midY = size.height / 2
            for i in 0..<count {
                let x = CGFloat(i) * step
                let height = barHeight(index: i, count: count,
                                       level: currentLevel, recording: recording)
                let rect = CGRect(x: x, y: midY - height / 2, width: barWidth, height: height)
                let path = Path(roundedRect: rect, cornerRadius: barWidth / 2)
                let color = recording ? Design.signal : Design.textMuted.opacity(0.45)
                canvasContext.fill(path, with: .color(color))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: level) { _, newValue in
            smoothed = smoothed * 0.55 + newValue * 0.45
        }
        .onChange(of: isRecording) { _, recording in
            if !recording { smoothed = 0 }
        }
    }

    private func barHeight(index: Int, count: Int,
                           level: Float, recording: Bool) -> CGFloat {
        let center = Double(count - 1) / 2
        let distance = abs(Double(index) - center) / max(1, center)
        let centerBoost = 1.0 - distance * 0.35
        if !recording {
            // В покое — статичная waveform-подпись, как в макете.
            let pattern: [CGFloat] = [0.22, 0.48, 0.78, 0.42, 0.94, 0.58, 0.34, 0.7,
                                      1.0, 0.64, 0.38, 0.82, 0.52, 0.3, 0.72, 0.46, 0.22]
            let value = pattern[index % pattern.count]
            return max(3, value * centerBoost * 24)
        }
        // RMS микрофона обычно 0.01–0.1; sqrt даёт заметный диапазон
        // высот при обычной громкости речи. Минимум 6px — «дыхание» в тишине.
        let energy = min(1, max(0, sqrt(Double(level)) * 3.0))
        return max(6, energy * centerBoost * 24)
    }
}

/// Хозяин NSPanel: плашка по центру экрана снизу, поверх всех окон,
/// не активируется (не перебивает фокус поля, куда вставляем текст).
@MainActor
final class DictationOverlayController {
    static let shared = DictationOverlayController()

    private var panel: NSPanel?
    private var hosting: NSHostingView<DictationOverlayView>?

    private init() {}

    func show(engine: DictationEngine) {
        if let panel, panel.isVisible {
            panel.orderFrontRegardless()
            return
        }
        let view = DictationOverlayView(engine: engine, onCancel: { [weak self] in
            self?.cancel(engine: engine)
        })
        let hosting = NSHostingView(rootView: view)
        hosting.translatesAutoresizingMaskIntoConstraints = false

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 360, height: 64),
            styleMask: [.nonactivatingPanel],
            backing: .buffered, defer: true)
        panel.contentView = hosting
        panel.isOpaque = false
        panel.backgroundColor = .clear
        // Тень рисует сама SwiftUI-капсула; у прямоугольной панели
        // своя тень давала тонкую квадратную рамку вокруг плашки.
        panel.hasShadow = false
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        positionBottomCenter(panel)

        self.panel = panel
        self.hosting = hosting
        panel.orderFrontRegardless()
    }

    func hide() {
        panel?.orderOut(nil)
        panel = nil
        hosting = nil
    }

    /// Отмена: остановить запись и убрать плашку. Текст не копируется
    /// и не вставляется в активное поле.
    func cancel(engine: DictationEngine) {
        engine.cancelRecording()
        hide()
    }

    var isVisible: Bool { panel?.isVisible ?? false }

    private func positionBottomCenter(_ panel: NSPanel) {
        let screen = NSScreen.main?.visibleFrame
            ?? NSScreen.main?.frame ?? .zero
        let width: CGFloat = 360
        let height: CGFloat = 64
        let x = screen.midX - width / 2
        let y = screen.minY + 40 // отступ от низа экрана
        panel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
    }
}
