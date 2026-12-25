import SwiftUI
import AppKit
import Combine
import CoreGraphics

/// Полноценный редактор скриншота в отдельном плавающем окне:
/// стрелка, линия, рамка, эллипс, текст, карандаш, маркер, блюр, скрытие,
/// нумерованные шаги, заливка, undo/redo, OCR и экспорт в PNG.
struct ScreenshotEditorView: View {
    @ObservedObject var service: ScreenshotService
    let settings: AppSettings
    @ObservedObject private var l10n = L10n.shared
    var onClose: (() -> Void)? = nil

    @State private var tool: Tool = .arrow
    @State private var brush: NSColor = Design.nsSignal
    @State private var lineWidth: CGFloat = 3
    @State private var markerWidth: CGFloat = 6
    @State private var blurSize: CGFloat = 18
    @State private var stepRadius: CGFloat = 13
    @State private var fillShapes = false
    @State private var fillColor: NSColor = Design.nsSignal
    @State private var fillOpacity: CGFloat = 0.35
    @State private var showFillPopover = false
    @State private var annotations: [Annotation] = []
    @State private var undoStack: [EditorSnapshot] = []
    @State private var redoStack: [EditorSnapshot] = []
    @State private var cropRect: CGRect?
    /// Текущий жест — точки в нормированных координатах 0…1.
    @State private var current: [CGPoint] = []
    @State private var textField: TextFieldAnnotation?
    @State private var containerSize: CGSize = .zero
    @State private var imageRect: CGRect = .zero
    @State private var composedImage: NSImage?
    @State private var composedRep: NSBitmapImageRep?
    @State private var bannerMessage: String?
    @State private var isRecognizing = false
    @State private var screenPermissionGranted = ScreenRecordingPermission.isGranted
    @State private var zoom: CGFloat = 1
    @State private var pan: CGSize = .zero
    @State private var panDragStart: CGSize?
    @State private var panMouseStart: CGPoint?
    @State private var panMouseStartOffset: CGSize = .zero
    @State private var zoomMonitor: Any?
    @State private var hoverPoint: CGPoint?
    @State private var loupeImage: NSImage?
    @State private var loupeHex = ""
    @State private var toolBeforeEyedropper: Tool?
    @State private var ocrLines: [ScreenshotService.OCRLine] = []
    @State private var hoveredOCRLine: UUID?
    @State private var copiedOCRLine: UUID?
    @State private var isPreparingOCR = false

    enum Tool: String, CaseIterable, Identifiable {
        case arrow, line, rect, ellipse, text, marker, highlighter, blur, redact, step, crop, eyedropper, ocrSelect
        var id: String { rawValue }
        var label: String { switch self {
            case .arrow: return L("Стрелка")
            case .line: return L("Линия")
            case .rect: return L("Рамка")
            case .ellipse: return L("Эллипс")
            case .text: return L("Текст")
            case .marker: return L("Карандаш")
            case .highlighter: return L("Маркер")
            case .blur: return L("Блюр")
            case .redact: return L("Скрыть")
            case .step: return L("Шаг")
            case .crop: return L("Обрезать")
            case .eyedropper: return L("Пипетка")
            case .ocrSelect: return L("Копировать текст")
        } }
        var icon: String { switch self {
            case .arrow: return "arrow.up.right"
            case .line: return "line.diagonal"
            case .rect: return "rectangle"
            case .ellipse: return "circle"
            case .text: return "textformat"
            case .marker: return "pencil.tip"
            case .highlighter: return "highlighter"
            case .blur: return "aqi.medium"
            case .redact: return "eye.slash"
            case .step: return "1.circle"
            case .crop: return "crop"
            case .eyedropper: return "eyedropper"
            case .ocrSelect: return "text.cursor"
        } }
    }

    /// Снимок состояния редактора для undo/redo: база + аннотации.
    struct EditorSnapshot {
        let image: NSImage
        let annotations: [Annotation]
    }

    enum LineKind {
        case arrow, line, marker, highlighter
    }

    enum ShapeKind {
        case rect, ellipse
    }

    enum Annotation: Identifiable {
        /// Все координаты нормированы 0…1 — не зависят от размера окна и экспорта.
        case line(id: UUID, points: [CGPoint], color: NSColor, width: CGFloat, kind: LineKind)
        case text(id: UUID, point: CGPoint, text: String, color: NSColor)
        case shape(id: UUID, kind: ShapeKind, rect: CGRect, color: NSColor, width: CGFloat, filled: Bool, fillColor: NSColor)
        case blur(id: UUID, rect: CGRect, size: CGFloat)
        case redact(id: UUID, rect: CGRect)
        case step(id: UUID, point: CGPoint, number: Int, color: NSColor, radius: CGFloat, filled: Bool, fillColor: NSColor)

        var id: UUID { switch self {
            case .line(let id, _, _, _, _): return id
            case .text(let id, _, _, _): return id
            case .shape(let id, _, _, _, _, _, _): return id
            case .blur(let id, _, _): return id
            case .redact(let id, _): return id
            case .step(let id, _, _, _, _, _, _): return id
        } }
    }

    struct TextFieldAnnotation: Identifiable {
        let id = UUID()
        /// Нормированная точка.
        var point: CGPoint
        var text: String = ""
    }

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider()
            if !screenPermissionGranted {
                ScreenRecordingPermissionCard(onChanged: { refreshPermission() })
                    .padding(.horizontal, 14)
                    .padding(.top, 10)
            }
            if let error = service.errorMessage {
                Design.banner(error, tint: Design.danger)
                    .padding(.horizontal, 14)
                    .padding(.top, 10)
            }
            if let bannerMessage {
                Design.banner(bannerMessage, icon: "checkmark.circle.fill", tint: Design.mint)
                    .padding(.horizontal, 14)
                    .padding(.top, 10)
            }
            if service.capturedImage == nil {
                ContentUnavailableView(
                    L("Нет скриншота"),
                    systemImage: "photo.on.rectangle",
                    description: Text(L("Выделите область экрана или снимите весь экран — кадр появится здесь.")))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                editorCanvas
            }
            Rectangle().fill(Design.hairline).frame(height: 1)
            statusBar
        }
        .background(Design.backgroundGradient)
        .onAppear {
            refreshPermission()
            resetForNewImage()
            installZoomMonitor()
        }
        .onDisappear {
            removeZoomMonitor()
            ColorPanelController.shared.close()
        }
        .onReceive(service.$captureID) { _ in
            resetForNewImage()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshPermission()
        }
        .onChange(of: tool) { oldValue, newValue in
            hoverPoint = nil
            hoveredOCRLine = nil
            copiedOCRLine = nil
            showFillPopover = false
            ColorPanelController.shared.close()
            if newValue != .crop {
                cropRect = nil
            }
            if newValue == .eyedropper && oldValue != .eyedropper {
                toolBeforeEyedropper = oldValue
            }
            if newValue == .ocrSelect && ocrLines.isEmpty {
                prepareOCR()
            }
        }
        .onChange(of: fillShapes) { _, newValue in
            if !newValue {
                showFillPopover = false
                ColorPanelController.shared.close()
            }
        }
        .onExitCommand {
            if cropRect != nil {
                cropRect = nil
            } else if tool == .crop {
                tool = .arrow
            } else if textField != nil {
                textField = nil
            } else {
                onClose?()
            }
        }
    }

    // MARK: - Toolbar

    private var toolbar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(Tool.allCases) { item in
                    let active = tool == item
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            tool = item
                        }
                        current = []
                        textField = nil
                    } label: {
                        Image(systemName: item.icon)
                            .font(.system(size: 13, weight: .semibold))
                            .frame(width: 32, height: 30)
                            .foregroundStyle(active ? Design.sky : Design.textMuted)
                            .background(
                                RoundedRectangle(cornerRadius: 9)
                                    .fill(active ? Design.sky.opacity(0.18) : Color.clear))
                            .overlay(
                                RoundedRectangle(cornerRadius: 9)
                                    .stroke(active ? Design.sky.opacity(0.35) : Color.clear, lineWidth: 0.75))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(item.label)
                }
                Button { rotateImage(clockwise: !NSEvent.modifierFlags.contains(.option)) } label: {
                    Image(systemName: "rotate.right")
                }
                .buttonStyle(Design.IconButtonStyle(size: 30))
                .help(L("Повернуть на 90° (⌥ — против часовой)"))
                Spacer()
                Button { undo() } label: { Image(systemName: "arrow.uturn.backward") }
                    .buttonStyle(Design.IconButtonStyle(size: 30))
                    .disabled(undoStack.isEmpty)
                    .help(L("Отменить (⌘Z)"))
                    .keyboardShortcut("z", modifiers: .command)
                Button { redo() } label: { Image(systemName: "arrow.uturn.forward") }
                    .buttonStyle(Design.IconButtonStyle(size: 30))
                    .disabled(redoStack.isEmpty)
                    .help(L("Повторить (⇧⌘Z)"))
                    .keyboardShortcut("z", modifiers: [.command, .shift])
                Button { clearAll() } label: { Image(systemName: "trash") }
                    .buttonStyle(Design.IconButtonStyle(size: 30))
                    .disabled(annotations.isEmpty)
                    .help(L("Очистить всё"))
            }
            HStack(spacing: 12) {
                AnchoredColorButton(color: $brush, help: L("Цвет обводки"))
                Text(L("Цвет"))
                    .font(.system(size: 11))
                    .foregroundStyle(Design.textMuted)
                    .lineLimit(1)
                    .fixedSize()
                if let sizeBinding {
                    HStack(spacing: 8) {
                        Text(sizeLabel)
                            .font(.system(size: 11))
                            .foregroundStyle(Design.textMuted)
                            .lineLimit(1)
                            .fixedSize()
                        Slider(value: sizeBinding, in: sizeRange, step: 1)
                            .frame(width: 140)
                            .controlSize(.small)
                            .tint(Design.sky)
                        Text("\(Int(sizeBinding.wrappedValue))")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(Design.textPrimary)
                            .frame(width: 24, alignment: .trailing)
                    }
                    .transition(.opacity.combined(with: .move(edge: .leading)))
                }
                if supportsFill {
                    Toggle(L("Заливка"), isOn: $fillShapes)
                        .toggleStyle(.checkbox)
                        .font(.system(size: 11))
                        .foregroundStyle(Design.textMuted)
                    if fillShapes {
                        Button { showFillPopover.toggle() } label: {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(Color(fillColor).opacity(max(fillOpacity, 0.18)))
                                    .frame(width: 12, height: 12)
                                    .overlay(Circle().stroke(Color.white.opacity(0.45), lineWidth: 0.5))
                                Text("\(Int((fillOpacity * 100).rounded()))%")
                                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                                    .foregroundStyle(Design.textPrimary)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 8).fill(Design.raised))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Design.hairlineStrong, lineWidth: 0.75))
                        }
                        .buttonStyle(.plain)
                        .help(L("Цвет и плотность заливки"))
                        .popover(isPresented: $showFillPopover, arrowEdge: .bottom) {
                            fillSettingsPopover
                        }
                    }
                }
                Spacer()
                Button { runOCR() } label: {
                    Label(isRecognizing ? L("Распознаю…") : L("Распознать текст"), systemImage: "text.viewfinder")
                }
                .buttonStyle(Design.SecondaryButtonStyle())
                .disabled(isRecognizing)
                Button { pinCurrent() } label: {
                    Label(L("Закрепить"), systemImage: "pin")
                }
                .buttonStyle(Design.SecondaryButtonStyle())
                .help(L("Закрепить скриншот поверх всех окон"))
                Button { save(toClipboard: true) } label: {
                    Label(L("Копировать"), systemImage: "doc.on.doc")
                }
                .buttonStyle(Design.SecondaryButtonStyle())
                .keyboardShortcut("c", modifiers: .command)
                Button { save(toClipboard: false) } label: {
                    Label(L("Сохранить…"), systemImage: "square.and.arrow.down")
                }
                .buttonStyle(Design.PrimaryButtonStyle())
                .keyboardShortcut("s", modifiers: .command)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Design.panel)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Design.hairline).frame(height: 1)
        }
    }

    // MARK: - Tool size

    /// Контекстный ползунок размера: показывается только для инструментов,
    /// у которых есть размер (кисть, маркер, кубики блюра).
    private var supportsFill: Bool {
        tool == .rect || tool == .ellipse || tool == .step
    }

    private var fillSettingsPopover: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Заливка"))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Design.textPrimary)
            HStack(spacing: 10) {
                Text(L("Цвет"))
                    .font(.system(size: 11))
                    .foregroundStyle(Design.textMuted)
                Spacer()
                AnchoredColorButton(color: $fillColor,
                                    preferTrailing: true,
                                    help: L("Цвет заливки"))
            }
            HStack(spacing: 8) {
                Text(L("Плотность"))
                    .font(.system(size: 11))
                    .foregroundStyle(Design.textMuted)
                    .lineLimit(1)
                    .fixedSize()
                Slider(value: $fillOpacity, in: 0.05...1, step: 0.05)
                    .frame(width: 140)
                    .controlSize(.small)
                    .tint(Design.sky)
                Text("\(Int((fillOpacity * 100).rounded()))%")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(Design.textPrimary)
                    .frame(width: 34, alignment: .trailing)
            }
        }
        .padding(14)
        .frame(width: 280)
        .background(Design.panel)
        .preferredColorScheme(.dark)
    }

    private func cropConfirmBar(_ rect: CGRect) -> some View {
        let imageSize = service.capturedImage?.size ?? .zero
        let w = Int((rect.width * imageSize.width).rounded())
        let h = Int((rect.height * imageSize.height).rounded())
        return HStack(spacing: 10) {
            Text("\(w) × \(h)")
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(Design.textMuted)
            Button(L("Обрезать")) { applyCrop() }
                .buttonStyle(Design.PrimaryButtonStyle())
            Button(L("Отмена")) { cropRect = nil }
                .buttonStyle(Design.SecondaryButtonStyle())
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 12).fill(Design.panel))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Design.hairline, lineWidth: 0.75))
        .shadow(color: .black.opacity(0.3), radius: 12, x: 0, y: 6)
    }

    private var sizeBinding: Binding<CGFloat>? {
        switch tool {
        case .arrow, .line, .rect, .ellipse: return $lineWidth
        case .marker, .highlighter: return $markerWidth
        case .blur: return $blurSize
        case .step: return $stepRadius
        case .text, .redact, .crop, .eyedropper, .ocrSelect: return nil
        }
    }

    private var sizeRange: ClosedRange<CGFloat> {
        switch tool {
        case .marker, .highlighter: return 1...48
        case .blur: return 4...48
        case .step: return 8...36
        default: return 1...24
        }
    }

    private var sizeLabel: String {
        switch tool {
        case .marker, .highlighter: return L("Маркер")
        case .blur: return L("Кубики блюра")
        case .step: return L("Шаг")
        default: return L("Кисть")
        }
    }

    private var statusBar: some View {
        HStack(spacing: 12) {
            if let image = service.capturedImage {
                Text(String(format: "%d × %d", Int(image.size.width), Int(image.size.height)))
            }
            Text(LF("%d аннотаций", annotations.count))
            Button {
                zoom = 1
                pan = .zero
                updateImageRect(containerSize)
            } label: {
                Text(String(format: "%.0f%%", zoom * 100))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(zoom == 1 ? Design.textMuted : Design.sky)
            }
            .buttonStyle(.plain)
            .help(L("Сбросить масштаб (колесо мыши или pinch — зум)"))
            if tool == .blur {
                Text(LF("Выделите область — кубики %d px", Int(blurSize)))
                    .foregroundStyle(Design.textFaint)
            } else if tool == .marker || tool == .highlighter {
                Text(LF("Размер маркера: %d", Int(markerWidth)))
                    .foregroundStyle(Design.textFaint)
            } else if tool == .step {
                Text(L("Клик — поставить номер шага"))
                    .foregroundStyle(Design.textFaint)
            } else if tool == .eyedropper {
                Text(L("Клик — скопировать цвет пикселя"))
                    .foregroundStyle(Design.textFaint)
            } else if tool == .ocrSelect {
                Text(isPreparingOCR ? L("Распознаю текст…") : L("Клик по блоку — скопировать · «Скопировать всё» в панели"))
                    .foregroundStyle(Design.textFaint)
            } else if tool == .crop {
                Text(cropRect == nil ? L("Выделите область для обрезки") : L("Нажмите «Обрезать» или выделите заново"))
                    .foregroundStyle(Design.textFaint)
            }
            Spacer()
            Text(L("колесо — зум · пробел / 2 пальца — двигать · ⌘C · ⌘S · Esc"))
                .foregroundStyle(Design.textFaint)
        }
        .font(.system(size: 11, design: .monospaced))
        .foregroundStyle(Design.textMuted)
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(Design.ink.opacity(0.7))
    }

    // MARK: - Canvas

    private var editorCanvas: some View {
        GeometryReader { proxy in
            let container = proxy.size
            ZStack {
                if let composedImage {
                    Image(nsImage: composedImage)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: imageRect.width, height: imageRect.height)
                        .position(x: imageRect.midX, y: imageRect.midY)
                }
                Canvas { context, _ in
                    drawPreview(in: &context)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0, coordinateSpace: .local)
                        .onChanged { value in handleDrag(value) }
                        .onEnded { _ in commitDrag() }
                )
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let location):
                        hoverPoint = location
                        updateHover(at: location)
                    case .ended:
                        hoverPoint = nil
                        hoveredOCRLine = nil
                    }
                }
                .overlay {
                    if tool == .ocrSelect && !ocrLines.isEmpty {
                        Canvas { context, _ in
                            drawOCRLines(in: &context)
                        }
                        .allowsHitTesting(false)
                    }
                    if tool == .eyedropper, let hoverPoint, let loupeImage {
                        ColorLoupeView(
                            image: loupeImage,
                            hex: loupeHex,
                            point: hoverPoint,
                            containerSize: container)
                    }
                }
                .overlay {
                    if let textField {
                        TextField(L("Текст"),
                                  text: Binding(get: { textField.text },
                                                set: { self.textField?.text = $0 }),
                                  onCommit: { commitTextField() })
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 180)
                            .position(viewPoint(textField.point))
                            .background(.white.opacity(0.95))
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                }
            }
            .frame(width: container.width, height: container.height)
            .clipped()
            .overlay(alignment: .bottomTrailing) {
                if !ocrLines.isEmpty {
                    ocrPanel
                        .padding(16)
                }
            }
            .overlay(alignment: .bottom) {
                if tool == .crop, let cropRect {
                    cropConfirmBar(cropRect)
                        .padding(.bottom, 16)
                }
            }
            .onAppear { updateImageRect(container) }
            .onChange(of: container) { _, newValue in updateImageRect(newValue) }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Design.detailGradient)
    }

    // MARK: - Coordinates

    private func fittedRect(imageSize: CGSize, in container: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0,
              container.width > 0, container.height > 0 else { return .zero }
        let scale = min(container.width / imageSize.width, container.height / imageSize.height)
        let width = imageSize.width * scale
        let height = imageSize.height * scale
        return CGRect(x: (container.width - width) / 2,
                      y: (container.height - height) / 2,
                      width: width, height: height)
    }

    private func updateImageRect(_ container: CGSize) {
        containerSize = container
        guard service.capturedImage != nil else {
            imageRect = .zero
            return
        }
        applyPan()
    }

    private func clampedImageRect(for container: CGSize) -> CGRect {
        guard let image = service.capturedImage else { return .zero }
        let base = fittedRect(imageSize: image.size, in: container)
        let width = base.width * zoom
        let height = base.height * zoom
        var x = (container.width - width) / 2 + pan.width
        var y = (container.height - height) / 2 + pan.height
        if width <= container.width {
            x = (container.width - width) / 2
        } else {
            x = min(0, max(container.width - width, x))
        }
        if height <= container.height {
            y = (container.height - height) / 2
        } else {
            y = min(0, max(container.height - height, y))
        }
        return CGRect(x: x, y: y, width: width, height: height)
    }

    private func applyPan() {
        guard containerSize.width > 0, containerSize.height > 0 else { return }
        imageRect = clampedImageRect(for: containerSize)
        let centeredX = (containerSize.width - imageRect.width) / 2
        let centeredY = (containerSize.height - imageRect.height) / 2
        pan = CGSize(width: imageRect.minX - centeredX, height: imageRect.minY - centeredY)
    }

    // MARK: - Zoom & pan

    private func installZoomMonitor() {
        guard zoomMonitor == nil else { return }
        zoomMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.scrollWheel, .magnify,
                       .rightMouseDown, .rightMouseDragged, .rightMouseUp,
                       .otherMouseDown, .otherMouseDragged, .otherMouseUp]
        ) { event in
            guard let window = event.window,
                  window.title == L("Omni — Скриншот"),
                  window.isKeyWindow else { return event }
            switch event.type {
            case .scrollWheel:
                let delta = event.scrollingDeltaY
                let precise = event.hasPreciseScrollingDeltas
                let zoomModifier = event.modifierFlags.contains(.command)
                    || event.modifierFlags.contains(.option)
                if precise && !zoomModifier {
                    pan(by: CGSize(width: event.scrollingDeltaX, height: event.scrollingDeltaY))
                } else {
                    guard abs(delta) > 0.01 else { return event }
                    let sensitivity: CGFloat = precise ? 0.005 : 0.05
                    let factor = 1 + min(max(delta * sensitivity, -0.4), 0.4)
                    zoom(by: factor)
                }
                return nil
            case .magnify:
                zoom(by: 1 + event.magnification)
                return nil
            case .rightMouseDown, .otherMouseDown:
                panMouseStart = event.locationInWindow
                panMouseStartOffset = pan
                return nil
            case .rightMouseDragged, .otherMouseDragged:
                guard let start = panMouseStart else { return event }
                let dx = event.locationInWindow.x - start.x
                let dy = -(event.locationInWindow.y - start.y)
                pan = CGSize(width: panMouseStartOffset.width + dx,
                             height: panMouseStartOffset.height + dy)
                applyPan()
                return nil
            case .rightMouseUp, .otherMouseUp:
                panMouseStart = nil
                return nil
            default:
                return event
            }
        }
    }

    private func removeZoomMonitor() {
        if let zoomMonitor {
            NSEvent.removeMonitor(zoomMonitor)
            self.zoomMonitor = nil
        }
    }

    private func zoom(by factor: CGFloat) {
        guard let image = service.capturedImage,
              containerSize.width > 0, containerSize.height > 0 else { return }
        let newZoom = min(max(zoom * factor, 0.5), 5.0)
        guard abs(newZoom - zoom) > 0.001 else { return }
        let oldRect = imageRect
        let center = CGPoint(x: containerSize.width / 2, y: containerSize.height / 2)
        let nx = oldRect.width > 0 ? (center.x - oldRect.minX) / oldRect.width : 0.5
        let ny = oldRect.height > 0 ? (center.y - oldRect.minY) / oldRect.height : 0.5
        zoom = newZoom
        if newZoom <= 1 {
            pan = .zero
        } else {
            let base = fittedRect(imageSize: image.size, in: containerSize)
            let width = base.width * newZoom
            let height = base.height * newZoom
            let originX = center.x - nx * width
            let originY = center.y - ny * height
            let centeredX = (containerSize.width - width) / 2
            let centeredY = (containerSize.height - height) / 2
            pan = CGSize(width: originX - centeredX, height: originY - centeredY)
        }
        applyPan()
    }

    private func pan(by delta: CGSize) {
        guard zoom > 1 else { return }
        pan = CGSize(width: pan.width + delta.width, height: pan.height + delta.height)
        applyPan()
    }

    private func viewPoint(_ point: CGPoint) -> CGPoint {
        CGPoint(x: imageRect.minX + point.x * imageRect.width,
                y: imageRect.minY + point.y * imageRect.height)
    }

    private func viewRect(_ rect: CGRect) -> CGRect {
        CGRect(x: imageRect.minX + rect.minX * imageRect.width,
               y: imageRect.minY + rect.minY * imageRect.height,
               width: rect.width * imageRect.width,
               height: rect.height * imageRect.height)
    }

    private func normalize(_ point: CGPoint) -> CGPoint {
        guard imageRect.width > 0, imageRect.height > 0 else { return .zero }
        let x = (point.x - imageRect.minX) / imageRect.width
        let y = (point.y - imageRect.minY) / imageRect.height
        return CGPoint(x: min(1, max(0, x)), y: min(1, max(0, y)))
    }

    private func normalizedRect(_ a: CGPoint, _ b: CGPoint) -> CGRect {
        CGRect(x: min(a.x, b.x), y: min(a.y, b.y),
               width: abs(b.x - a.x), height: abs(b.y - a.y))
    }

    private func nsRect(_ rect: CGRect, size: CGSize) -> NSRect {
        NSRect(x: rect.minX * size.width,
               y: (1 - rect.maxY) * size.height,
               width: rect.width * size.width,
               height: rect.height * size.height)
    }

    // MARK: - Preview drawing (SwiftUI Canvas)

    private func drawPreview(in context: inout GraphicsContext) {
        if tool == .crop, current.isEmpty, let cropRect {
            drawCropOverlay(cropRect, in: &context)
            return
        }
        guard !current.isEmpty else { return }
        switch tool {
        case .marker:
            guard current.count > 1 else { return }
            drawAnnotation(.line(id: UUID(), points: current, color: brush, width: markerWidth, kind: .marker), in: &context)
        case .highlighter:
            guard current.count > 1 else { return }
            drawAnnotation(.line(id: UUID(), points: current, color: brush, width: markerWidth, kind: .highlighter), in: &context)
        case .arrow:
            guard current.count == 2 else { return }
            drawAnnotation(.line(id: UUID(), points: current, color: brush, width: lineWidth, kind: .arrow), in: &context)
        case .line:
            guard current.count == 2 else { return }
            drawAnnotation(.line(id: UUID(), points: current, color: brush, width: lineWidth, kind: .line), in: &context)
        case .rect:
            guard current.count == 2 else { return }
            let rect = normalizedRect(current[0], current[1])
            drawAnnotation(.shape(id: UUID(), kind: .rect, rect: rect, color: brush, width: lineWidth,
                                  filled: fillShapes, fillColor: fillColor.withAlphaComponent(fillOpacity)), in: &context)
        case .ellipse:
            guard current.count == 2 else { return }
            let rect = normalizedRect(current[0], current[1])
            drawAnnotation(.shape(id: UUID(), kind: .ellipse, rect: rect, color: brush, width: lineWidth,
                                  filled: fillShapes, fillColor: fillColor.withAlphaComponent(fillOpacity)), in: &context)
        case .blur:
            guard current.count == 2 else { return }
            drawAnnotation(.blur(id: UUID(), rect: normalizedRect(current[0], current[1]), size: blurSize), in: &context)
        case .redact:
            guard current.count == 2 else { return }
            drawAnnotation(.redact(id: UUID(), rect: normalizedRect(current[0], current[1])), in: &context)
        case .crop:
            guard current.count == 2 else { return }
            drawCropOverlay(normalizedRect(current[0], current[1]), in: &context)
        case .text, .step, .eyedropper, .ocrSelect:
            break
        }
    }

    private func drawCropOverlay(_ rect: CGRect, in context: inout GraphicsContext) {
        let r = viewRect(rect)
        guard r.width > 1, r.height > 1 else { return }
        var dimPath = Path(imageRect)
        dimPath.addRect(r)
        context.fill(dimPath, with: .color(.black.opacity(0.5)),
                      style: FillStyle(eoFill: true))
        context.stroke(Path(r), with: .color(.white), lineWidth: 1.5)
        var grid = Path()
        for i in 1...2 {
            let x = r.minX + r.width * CGFloat(i) / 3
            grid.move(to: CGPoint(x: x, y: r.minY))
            grid.addLine(to: CGPoint(x: x, y: r.maxY))
            let y = r.minY + r.height * CGFloat(i) / 3
            grid.move(to: CGPoint(x: r.minX, y: y))
            grid.addLine(to: CGPoint(x: r.maxX, y: y))
        }
        context.stroke(grid, with: .color(.white.opacity(0.35)), lineWidth: 0.75)
    }

    private func drawAnnotation(_ annotation: Annotation, in context: inout GraphicsContext) {
        switch annotation {
        case .line(_, let points, let color, let width, let kind):
            let pts = points.map(viewPoint)
            guard pts.count >= 2 else { return }
            var path = Path()
            path.move(to: pts[0])
            for p in pts.dropFirst() { path.addLine(to: p) }
            let strokeColor: Color
            let lineWidth: CGFloat
            switch kind {
            case .highlighter:
                strokeColor = Color(color).opacity(0.35)
                lineWidth = width * 3 * zoom
            default:
                strokeColor = Color(color)
                lineWidth = width * zoom
            }
            context.stroke(path, with: .color(strokeColor),
                           style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
            if kind == .arrow {
                drawArrowHead(from: pts[pts.count - 2], to: pts[pts.count - 1],
                              color: Color(color), width: width * zoom, in: &context)
            }
        case .text(_, let point, let text, let color):
            let font = Font.system(size: 16 * zoom, weight: .bold)
            context.draw(Text(text).font(font).foregroundColor(Color(color)),
                         at: viewPoint(point), anchor: .topLeading)
        case .shape(_, let kind, let rect, let color, let width, let filled, let fillColor):
            let r = viewRect(rect)
            let path = kind == .rect ? Path(roundedRect: r, cornerRadius: 2) : Path(ellipseIn: r)
            if filled {
                context.fill(path, with: .color(Color(fillColor)))
            }
            context.stroke(path, with: .color(Color(color)), lineWidth: width * zoom)
        case .blur(_, let rect, let size):
            let r = viewRect(rect)
            context.fill(Path(roundedRect: r, cornerRadius: 2), with: .color(.white.opacity(0.25)))
            context.stroke(Path(roundedRect: r, cornerRadius: 2),
                           with: .color(.white.opacity(0.85)),
                           style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
            context.draw(Text(LF("Блюр %d", Int(size))).font(.caption2).foregroundColor(.white),
                         at: CGPoint(x: r.midX, y: r.midY), anchor: .center)
        case .redact(_, let rect):
            context.fill(Path(roundedRect: viewRect(rect), cornerRadius: 2), with: .color(.black))
        case .step(_, let point, let number, let color, let stepRadius, let filled, let fillColor):
            let center = viewPoint(point)
            let radius = stepRadius * zoom
            let circle = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                                                width: radius * 2, height: radius * 2))
            if filled {
                context.fill(circle, with: .color(Color(fillColor)))
            }
            context.stroke(circle, with: .color(Color(color)), lineWidth: 2 * zoom)
            context.draw(Text("\(number)").font(.system(size: radius, weight: .bold)).foregroundColor(Color(color)),
                         at: center, anchor: .center)
        }
    }

    private func drawArrowHead(from start: CGPoint, to end: CGPoint,
                               color: Color, width: CGFloat, in context: inout GraphicsContext) {
        let angle = atan2(end.y - start.y, end.x - start.x)
        let headLength = max(10, width * 3.5)
        let spread: CGFloat = .pi / 7
        let p1 = CGPoint(x: end.x - headLength * cos(angle - spread),
                         y: end.y - headLength * sin(angle - spread))
        let p2 = CGPoint(x: end.x - headLength * cos(angle + spread),
                         y: end.y - headLength * sin(angle + spread))
        var path = Path()
        path.move(to: p1)
        path.addLine(to: end)
        path.addLine(to: p2)
        context.stroke(path, with: .color(color),
                       style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    // MARK: - Gestures

    private func handleDrag(_ value: DragGesture.Value) {
        // Клик/рисование на скриншоте закрывает палитру цвета.
        if ColorPanelController.shared.isVisible {
            ColorPanelController.shared.close()
        }
        // Пробел + перетаскивание — панорамирование увеличенного изображения.
        if CGEventSource.keyState(.combinedSessionState, key: 49) {
            if panDragStart == nil {
                panDragStart = pan
                current = []
            }
            let startPan = panDragStart ?? pan
            pan = CGSize(width: startPan.width + value.translation.width,
                         height: startPan.height + value.translation.height)
            applyPan()
            return
        }
        let start = normalize(value.startLocation)
        let point = normalize(value.location)
        switch tool {
        case .marker, .highlighter:
            if current.isEmpty { current = [start] }
            current.append(point)
        case .arrow, .line, .rect, .ellipse, .blur, .redact, .crop:
            current = [start, point]
        case .text, .step, .eyedropper, .ocrSelect:
            current = [point]
        }
    }

    private func commitDrag() {
        if panDragStart != nil {
            panDragStart = nil
            current = []
            return
        }
        guard !current.isEmpty, imageRect.width > 0, imageRect.height > 0 else {
            current = []
            return
        }
        switch tool {
        case .marker:
            commit(.line(id: UUID(), points: current, color: brush, width: markerWidth, kind: .marker))
        case .highlighter:
            commit(.line(id: UUID(), points: current, color: brush, width: markerWidth, kind: .highlighter))
        case .arrow:
            guard current.count == 2 else { current = []; return }
            commit(.line(id: UUID(), points: current, color: brush, width: lineWidth, kind: .arrow))
        case .line:
            guard current.count == 2 else { current = []; return }
            commit(.line(id: UUID(), points: current, color: brush, width: lineWidth, kind: .line))
        case .rect, .ellipse:
            guard current.count == 2 else { current = []; return }
            let rect = normalizedRect(current[0], current[1])
            guard rect.width > 0.002, rect.height > 0.002 else { current = []; return }
            commit(.shape(id: UUID(), kind: tool == .rect ? .rect : .ellipse,
                          rect: rect, color: brush, width: lineWidth, filled: fillShapes,
                          fillColor: fillColor.withAlphaComponent(fillOpacity)))
        case .blur:
            guard current.count == 2 else { current = []; return }
            let rect = normalizedRect(current[0], current[1])
            guard rect.width > 0.002, rect.height > 0.002 else { current = []; return }
            commit(.blur(id: UUID(), rect: rect, size: blurSize))
        case .redact:
            guard current.count == 2 else { current = []; return }
            let rect = normalizedRect(current[0], current[1])
            guard rect.width > 0.002, rect.height > 0.002 else { current = []; return }
            commit(.redact(id: UUID(), rect: rect))
        case .text:
            textField = TextFieldAnnotation(point: current[0])
        case .step:
            let maxNumber = annotations.compactMap { annotation -> Int? in
                if case .step(_, _, let number, _, _, _, _) = annotation { return number }
                return nil
            }.max() ?? 0
            commit(.step(id: UUID(), point: current[0], number: maxNumber + 1,
                         color: brush, radius: stepRadius, filled: fillShapes,
                         fillColor: fillColor.withAlphaComponent(fillOpacity)))
        case .crop:
            guard current.count == 2 else { current = []; return }
            let rect = normalizedRect(current[0], current[1])
            if rect.width > 0.01, rect.height > 0.01 {
                cropRect = rect
            } else {
                cropRect = nil
            }
        case .eyedropper:
            if let point = current.first { copyColor(at: point) }
        case .ocrSelect:
            if let point = current.first { copyOCRText(at: point) }
        }
        current = []
    }

    private func commitTextField() {
        guard let field = textField,
              !field.text.trimmingCharacters(in: .whitespaces).isEmpty else {
            textField = nil
            return
        }
        commit(.text(id: UUID(), point: field.point, text: field.text, color: brush))
        textField = nil
    }

    // MARK: - Annotations stack

    private func currentSnapshot() -> EditorSnapshot? {
        guard let image = service.capturedImage else { return nil }
        return EditorSnapshot(image: image, annotations: annotations)
    }

    private func pushUndoSnapshot() {
        guard let snapshot = currentSnapshot() else { return }
        undoStack.append(snapshot)
        redoStack.removeAll()
    }

    private func restore(_ snapshot: EditorSnapshot) {
        let imageChanged = service.capturedImage !== snapshot.image
        if imageChanged {
            service.replaceImage(snapshot.image)
        }
        annotations = snapshot.annotations
        cropRect = nil
        current = []
        ocrLines = []
        hoveredOCRLine = nil
        copiedOCRLine = nil
        if imageChanged {
            zoom = 1
            pan = .zero
            updateImageRect(containerSize)
        }
        refreshComposite()
    }

    private func commit(_ annotation: Annotation) {
        pushUndoSnapshot()
        annotations.append(annotation)
        refreshComposite()
    }

    private func undo() {
        guard let previous = undoStack.popLast(), let current = currentSnapshot() else { return }
        redoStack.append(current)
        restore(previous)
    }

    private func redo() {
        guard let next = redoStack.popLast(), let current = currentSnapshot() else { return }
        undoStack.append(current)
        restore(next)
    }

    private func clearAll() {
        guard !annotations.isEmpty else { return }
        pushUndoSnapshot()
        annotations.removeAll()
        refreshComposite()
    }

    // MARK: - Crop & rotate

    private func applyCrop() {
        guard let image = service.capturedImage, let rect = cropRect else { return }
        let base = renderComposite(image)
        guard let cropped = Self.croppedImage(from: base, normalizedRect: rect) else {
            cropRect = nil
            return
        }
        pushUndoSnapshot()
        service.replaceImage(cropped)
        annotations = []
        cropRect = nil
        tool = .arrow
        zoom = 1
        pan = .zero
        refreshComposite()
        updateImageRect(containerSize)
        bannerMessage = LF("Обрезано: %d×%d", Int(cropped.size.width), Int(cropped.size.height))
        clearBanner(after: 2)
    }

    private func rotateImage(clockwise: Bool) {
        guard let image = service.capturedImage else { return }
        let base = renderComposite(image)
        guard let rotated = Self.rotatedImage(from: base, clockwise: clockwise) else { return }
        pushUndoSnapshot()
        service.replaceImage(rotated)
        annotations = []
        cropRect = nil
        zoom = 1
        pan = .zero
        refreshComposite()
        updateImageRect(containerSize)
        bannerMessage = clockwise ? L("Повёрнуто на 90° по часовой") : L("Повёрнуто на 90° против часовой")
        clearBanner(after: 2)
    }

    private static func croppedImage(from image: NSImage, normalizedRect rect: CGRect) -> NSImage? {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let width = CGFloat(cg.width)
        let height = CGFloat(cg.height)
        let pixelRect = CGRect(x: rect.minX * width,
                               y: rect.minY * height,
                               width: rect.width * width,
                               height: rect.height * height).integral
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        let clamped = pixelRect.intersection(bounds)
        guard clamped.width >= 1, clamped.height >= 1,
              let cropped = cg.cropping(to: clamped) else { return nil }
        return NSImage(cgImage: cropped,
                       size: NSSize(width: cropped.width, height: cropped.height))
    }

    private static func rotatedImage(from image: NSImage, clockwise: Bool) -> NSImage? {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let width = cg.width
        let height = cg.height
        let newWidth = height
        let newHeight = width
        guard let context = CGContext(
            data: nil,
            width: newWidth,
            height: newHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.translateBy(x: CGFloat(newWidth) / 2, y: CGFloat(newHeight) / 2)
        context.rotate(by: clockwise ? -.pi / 2 : .pi / 2)
        context.draw(cg, in: CGRect(x: -CGFloat(width) / 2,
                                    y: -CGFloat(height) / 2,
                                    width: CGFloat(width),
                                    height: CGFloat(height)))
        guard let result = context.makeImage() else { return nil }
        return NSImage(cgImage: result,
                       size: NSSize(width: result.width, height: result.height))
    }

    private func resetForNewImage() {
        annotations = []
        undoStack = []
        redoStack = []
        cropRect = nil
        current = []
        textField = nil
        bannerMessage = nil
        zoom = 1
        pan = .zero
        panDragStart = nil
        panMouseStart = nil
        hoverPoint = nil
        loupeImage = nil
        loupeHex = ""
        ocrLines = []
        hoveredOCRLine = nil
        copiedOCRLine = nil
        isPreparingOCR = false
        toolBeforeEyedropper = nil
        composedImage = service.capturedImage
        rebuildComposedRep()
        updateImageRect(containerSize)
    }

    // MARK: - Loupe & OCR click

    private func updateHover(at location: CGPoint) {
        guard imageRect.width > 0, imageRect.height > 0 else { return }
        let point = normalize(location)
        switch tool {
        case .eyedropper:
            if let color = sampleColor(at: point) {
                loupeHex = color.hexString
                loupeImage = composedLoupeImage(at: point)
            }
        case .ocrSelect:
            hoveredOCRLine = ocrLines.first(where: { $0.rect.contains(point) })?.id
        default:
            break
        }
    }

    private func copyColor(at point: CGPoint) {
        guard let color = sampleColor(at: point) else { return }
        let hex = color.hexString
        PasteHelper.copy(hex)
        // Пипетка одноразовая: после выбора цвета лупа и инструмент исчезают.
        hoverPoint = nil
        loupeImage = nil
        loupeHex = ""
        let restore = toolBeforeEyedropper ?? .arrow
        toolBeforeEyedropper = nil
        tool = restore
        bannerMessage = LF("Цвет %@ скопирован в буфер", hex)
        clearBanner(after: 2.5)
    }

    private func prepareOCR() {
        guard !isPreparingOCR else { return }
        isPreparingOCR = true
        Task {
            let lines = await service.recognizeLines(in: composedImage)
            ocrLines = lines
            isPreparingOCR = false
            if lines.isEmpty {
                bannerMessage = L("Текст на скриншоте не найден")
            } else {
                bannerMessage = LF("Найдено блоков: %d. Кликните по блоку — скопируется.", lines.count)
            }
            clearBanner(after: 4)
        }
    }

    private var ocrPanel: some View {
        HStack(spacing: 10) {
            Image(systemName: "text.viewfinder")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Design.sky)
            Text(LF("Блоков: %d", ocrLines.count))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Design.textPrimary)
                .lineLimit(1)
            Button { copyAllOCRText() } label: {
                Label(L("Скопировать всё"), systemImage: "doc.on.doc")
            }
            .buttonStyle(Design.SecondaryButtonStyle())
            Button { clearOCRSelection() } label: {
                Image(systemName: "xmark")
            }
            .buttonStyle(Design.IconButtonStyle(size: 26))
            .help(L("Скрыть OCR-блоки"))
        }
        .padding(10)
        .background(Design.glassBackground(radius: 12))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func clearOCRSelection() {
        ocrLines = []
        hoveredOCRLine = nil
        copiedOCRLine = nil
        if tool == .ocrSelect { tool = .arrow }
    }

    private func copyAllOCRText() {
        let text = ocrLines.map(\.text).joined(separator: "\n")
        guard !text.isEmpty else { return }
        let count = ocrLines.count
        PasteHelper.copy(text)
        clearOCRSelection()
        bannerMessage = LF("Скопированы все блоки (%d)", count)
        clearBanner(after: 2.5)
    }

    private func copyOCRText(at point: CGPoint) {
        if ocrLines.isEmpty {
            prepareOCR()
            return
        }
        let line = ocrLines.first(where: { $0.rect.contains(point) }) ?? nearestOCRLine(to: point)
        guard let line else {
            bannerMessage = L("Кликните по строке текста")
            clearBanner(after: 2)
            return
        }
        PasteHelper.copy(line.text)
        let preview = line.text.replacingOccurrences(of: "\n", with: " ")
        clearOCRSelection()
        bannerMessage = LF("Скопировано: %@", String(preview.prefix(48)))
        clearBanner(after: 2.5)
    }

    private func nearestOCRLine(to point: CGPoint) -> ScreenshotService.OCRLine? {
        var best: (ScreenshotService.OCRLine, CGFloat)?
        for line in ocrLines {
            let dx = max(line.rect.minX - point.x, 0, point.x - line.rect.maxX)
            let dy = max(line.rect.minY - point.y, 0, point.y - line.rect.maxY)
            let distance = hypot(dx, dy)
            if distance <= 0.025, best == nil || distance < best!.1 {
                best = (line, distance)
            }
        }
        return best?.0
    }

    private func drawOCRLines(in context: inout GraphicsContext) {
        for line in ocrLines {
            let rect = viewRect(line.rect)
            let path = Path(roundedRect: rect, cornerRadius: 3)
            let hovered = hoveredOCRLine == line.id
            let copied = copiedOCRLine == line.id
            context.fill(path, with: .color(Design.sky.opacity(copied ? 0.28 : (hovered ? 0.18 : 0.06))))
            context.stroke(path,
                           with: .color((hovered || copied) ? Design.sky : Design.sky.opacity(0.65)),
                           lineWidth: (hovered || copied) ? 1.5 : 1)
        }
    }

    private func pinCurrent() {
        guard let image = service.capturedImage else { return }
        let rendered = renderComposite(image)
        ScreenshotPinController.shared.pin(rendered)
        bannerMessage = L("Скриншот закреплён поверх окон")
        clearBanner(after: 2.5)
    }

    private func clearBanner(after delay: TimeInterval) {
        let message = bannerMessage
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            if bannerMessage == message { bannerMessage = nil }
        }
    }

    private func refreshComposite() {
        guard let image = service.capturedImage else {
            composedImage = nil
            composedRep = nil
            return
        }
        composedImage = renderComposite(image)
        rebuildComposedRep()
    }

    private func rebuildComposedRep() {
        if let cg = composedImage?.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            composedRep = NSBitmapImageRep(cgImage: cg)
        } else {
            composedRep = nil
        }
    }

    /// Цвет пикселя с учётом уже нанесённых аннотаций (composedImage),
    /// а не только исходного кадра.
    private func sampleColor(at normalized: CGPoint) -> NSColor? {
        guard let rep = composedRep else { return service.color(at: normalized) }
        let px = Int(min(max(normalized.x, 0), 1) * CGFloat(max(0, rep.pixelsWide - 1)))
        let py = Int(min(max(normalized.y, 0), 1) * CGFloat(max(0, rep.pixelsHigh - 1)))
        guard let color = rep.colorAt(x: px, y: py) else { return nil }
        return color.usingColorSpace(.sRGB) ?? color
    }

    /// Увеличенный фрагмент composedImage вокруг пикселя — лупа видит аннотации.
    private func composedLoupeImage(at normalized: CGPoint, radius: Int = 10) -> NSImage? {
        guard let cgImage = composedImage?.cgImage(forProposedRect: nil, context: nil, hints: nil)
                ?? service.capturedImage?.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }
        let px = Int(min(max(normalized.x, 0), 1) * CGFloat(max(0, cgImage.width - 1)))
        let py = Int(min(max(normalized.y, 0), 1) * CGFloat(max(0, cgImage.height - 1)))
        let size = radius * 2 + 1
        let x = max(0, min(cgImage.width - size, px - radius))
        let y = max(0, min(cgImage.height - size, py - radius))
        guard let cropped = cgImage.cropping(to: CGRect(x: x, y: y, width: size, height: size)) else {
            return nil
        }
        return NSImage(cgImage: cropped, size: NSSize(width: size, height: size))
    }

    private func refreshPermission() {
        screenPermissionGranted = ScreenRecordingPermission.isGranted
    }

    // MARK: - OCR

    private func runOCR() {
        guard !isRecognizing else { return }
        isRecognizing = true
        hoveredOCRLine = nil
        copiedOCRLine = nil
        Task {
            let lines = await service.recognizeLines(in: composedImage)
            isRecognizing = false
            ocrLines = lines
            if lines.isEmpty {
                bannerMessage = L("Текст на скриншоте не найден")
            } else {
                tool = .ocrSelect
                bannerMessage = LF("Найдено блоков: %d. Кликните по блоку — скопируется.", lines.count)
            }
            clearBanner(after: 4)
        }
    }

    // MARK: - Export

    private func save(toClipboard: Bool) {
        guard let image = service.capturedImage else { return }
        let rendered = renderComposite(image)
        if toClipboard {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.writeObjects([rendered])
            let copiedMessage = L("Скопировано в буфер")
            bannerMessage = copiedMessage
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                if bannerMessage == copiedMessage { bannerMessage = nil }
            }
        } else {
            guard let data = rendered.tiffRepresentation,
                  let rep = NSBitmapImageRep(data: data),
                  let png = rep.representation(using: NSBitmapImageRep.FileType.png,
                                               properties: [:]) else {
                bannerMessage = L("Не удалось подготовить PNG")
                return
            }
            let directory = settings.screenshotSaveDirectoryURL
            let hasDirectory = FileManager.default.fileExists(atPath: directory.path)
                && FileManager.default.isWritableFile(atPath: directory.path)
            if hasDirectory {
                let base = "screenshot-\(Int(Date().timeIntervalSince1970))"
                let url = uniqueScreenshotURL(in: directory, baseName: base)
                do {
                    try png.write(to: url)
                    ScreenshotIndexStore.shared.index(url: url, image: rendered)
                    showSavedBanner(url.lastPathComponent)
                    return
                } catch {
                    bannerMessage = LF("Не удалось сохранить: %@", error.localizedDescription)
                    return
                }
            }
            let panel = NSSavePanel()
            panel.title = L("Сохранить скриншот")
            panel.allowedContentTypes = [.png]
            panel.nameFieldStringValue = "screenshot-\(Int(Date().timeIntervalSince1970)).png"
            if FileManager.default.fileExists(atPath: directory.path) {
                panel.directoryURL = directory
            }
            if panel.runModal() == .OK, let url = panel.url {
                do {
                    try png.write(to: url)
                    ScreenshotIndexStore.shared.index(url: url, image: rendered)
                    showSavedBanner(url.lastPathComponent)
                } catch {
                    bannerMessage = LF("Не удалось сохранить: %@", error.localizedDescription)
                }
            }
        }
    }

    private func uniqueScreenshotURL(in directory: URL, baseName: String) -> URL {
        var url = directory.appendingPathComponent("\(baseName).png")
        var index = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = directory.appendingPathComponent("\(baseName)-\(index).png")
            index += 1
        }
        return url
    }

    private func showSavedBanner(_ name: String) {
        let savedPrefix = L("Сохранено")
        bannerMessage = LF("Сохранено: %@", name)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            if bannerMessage?.hasPrefix(savedPrefix) == true { bannerMessage = nil }
        }
    }

    /// Рисует аннотации в координатах исходного изображения.
    /// Нормированные координаты (origin сверху-слева, как в Canvas)
    /// переводятся в AppKit-координаты (origin снизу-слева).
    private func renderComposite(_ image: NSImage) -> NSImage {
        let result = NSImage(size: image.size)
        result.lockFocus()
        image.draw(in: NSRect(origin: .zero, size: image.size))
        let size = image.size
        // Масштаб из точек превью в пиксели изображения считаем от базовой
        // (100%) ширины, чтобы толщина линии не менялась при отпускании
        // курсора и корректно масштабировалась вместе с зумом.
        let baseWidth = fittedRect(imageSize: size, in: containerSize).width
        let referenceWidth = baseWidth > 0 ? baseWidth : 900
        let k = size.width / max(1, referenceWidth)
        for annotation in annotations {
            switch annotation {
            case .line(_, let points, let color, let width, let kind):
                let pts = points.map { CGPoint(x: $0.x * size.width, y: (1 - $0.y) * size.height) }
                guard pts.count >= 2 else { continue }
                let path = NSBezierPath()
                path.move(to: pts[0])
                for p in pts.dropFirst() { path.line(to: p) }
                path.lineCapStyle = .round
                path.lineJoinStyle = .round
                var strokeColor = color
                var lineWidth = width * k
                if kind == .highlighter {
                    strokeColor = color.withAlphaComponent(0.35)
                    lineWidth = width * 3 * k
                }
                strokeColor.setStroke()
                path.lineWidth = lineWidth
                path.stroke()
                if kind == .arrow {
                    drawArrowHeadNS(from: pts[pts.count - 2], to: pts[pts.count - 1],
                                    color: color, width: width * k)
                }
            case .text(_, let point, let text, let color):
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.boldSystemFont(ofSize: 16 * k),
                    .foregroundColor: color,
                ]
                let p = CGPoint(x: point.x * size.width,
                                y: (1 - point.y) * size.height - 18 * k)
                (text as NSString).draw(at: p, withAttributes: attrs)
            case .shape(_, let kind, let rect, let color, let width, let filled, let fillColor):
                let r = nsRect(rect, size: size)
                let path = kind == .rect
                    ? NSBezierPath(roundedRect: r, xRadius: 2 * k, yRadius: 2 * k)
                    : NSBezierPath(ovalIn: r)
                if filled {
                    fillColor.setFill()
                    path.fill()
                }
                color.setStroke()
                path.lineWidth = width * k
                path.stroke()
            case .blur(_, let rect, let cube):
                let r = nsRect(rect, size: size)
                if let blurred = service.blurredImage(radius: cube) {
                    NSGraphicsContext.saveGraphicsState()
                    NSBezierPath(rect: r).addClip()
                    blurred.draw(in: NSRect(origin: .zero, size: size))
                    NSGraphicsContext.restoreGraphicsState()
                } else {
                    NSColor.black.withAlphaComponent(0.2).setFill()
                    NSBezierPath(rect: r).fill()
                }
            case .redact(_, let rect):
                NSColor.black.setFill()
                NSBezierPath(roundedRect: nsRect(rect, size: size),
                             xRadius: 2 * k, yRadius: 2 * k).fill()
            case .step(_, let point, let number, let color, let stepRadius, let filled, let fillColor):
                let center = CGPoint(x: point.x * size.width,
                                     y: (1 - point.y) * size.height)
                let radius = stepRadius * k
                let circle = NSBezierPath(ovalIn: NSRect(x: center.x - radius, y: center.y - radius,
                                                         width: radius * 2, height: radius * 2))
                if filled {
                    fillColor.setFill()
                    circle.fill()
                }
                color.setStroke()
                circle.lineWidth = 2 * k
                circle.stroke()
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.boldSystemFont(ofSize: radius),
                    .foregroundColor: color,
                ]
                let label = "\(number)" as NSString
                let labelSize = label.size(withAttributes: attrs)
                label.draw(at: CGPoint(x: center.x - labelSize.width / 2,
                                       y: center.y - labelSize.height / 2),
                           withAttributes: attrs)
            }
        }
        result.unlockFocus()
        return result
    }

    private func drawArrowHeadNS(from start: CGPoint, to end: CGPoint,
                                 color: NSColor, width: CGFloat) {
        let angle = atan2(end.y - start.y, end.x - start.x)
        let headLength = max(10, width * 3.5)
        let spread: CGFloat = .pi / 7
        let p1 = CGPoint(x: end.x - headLength * cos(angle - spread),
                         y: end.y - headLength * sin(angle - spread))
        let p2 = CGPoint(x: end.x - headLength * cos(angle + spread),
                         y: end.y - headLength * sin(angle + spread))
        let path = NSBezierPath()
        path.move(to: p1)
        path.line(to: end)
        path.line(to: p2)
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        color.setStroke()
        path.lineWidth = width
        path.stroke()
    }
}
