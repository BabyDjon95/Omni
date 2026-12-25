import SwiftUI
import AppKit
import Combine
import QuartzCore

/// Модель быстрого пикера: поиск и выбор записи с клавиатуры.
@MainActor
final class ClipboardPickerModel: ObservableObject {
    @Published var query = "" {
        didSet { selectedIndex = 0 }
    }
    @Published var selectedIndex = 0

    let manager: ClipboardManager
    private var cancellables = Set<AnyCancellable>()

    init(manager: ClipboardManager) {
        self.manager = manager
        // Новые записи в буфере должны появляться в открытом пикере.
        manager.$entries
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
                self?.clampSelection()
            }
            .store(in: &cancellables)
    }

    var filtered: [ClipboardEntry] {
        let q = query.trimmingCharacters(in: .whitespaces)
        let list = q.isEmpty ? manager.entries
            : manager.entries.filter {
                $0.textPreview.localizedCaseInsensitiveContains(q)
                    || ($0.ocrText?.localizedCaseInsensitiveContains(q) ?? false)
            }
        return Array(list.prefix(50))
    }

    func clampSelection() {
        let count = filtered.count
        if count == 0 { selectedIndex = 0 }
        else { selectedIndex = min(max(0, selectedIndex), count - 1) }
    }

    func move(_ delta: Int) {
        let count = filtered.count
        guard count > 0 else { return }
        selectedIndex = (selectedIndex + delta + count) % count
    }

    func selectedEntry() -> ClipboardEntry? {
        let list = filtered
        guard selectedIndex >= 0, selectedIndex < list.count else { return nil }
        return list[selectedIndex]
    }
}

struct ClipboardPickerView: View {
    @ObservedObject var model: ClipboardPickerModel
    @ObservedObject private var l10n = L10n.shared
    let onPick: (ClipboardEntry) -> Void

    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Design.textFaint)
                TextField(L("Поиск по буферу"), text: $model.query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .foregroundStyle(Design.textPrimary)
                    .focused($searchFocused)
                if !model.query.isEmpty {
                    Text("\(model.filtered.count)")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(Design.textMuted)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(RoundedRectangle(cornerRadius: 10).fill(Design.raised.opacity(0.7)))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Design.hairline, lineWidth: 0.75))
            .padding(12)

            Rectangle().fill(Design.hairline).frame(height: 1)

            if model.filtered.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "clipboard")
                        .font(.system(size: 26, weight: .medium))
                        .foregroundStyle(Design.textFaint)
                    Text(model.query.isEmpty ? L("Буфер пуст") : L("Ничего не найдено"))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Design.textMuted)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(Array(model.filtered.enumerated()), id: \.element.id) { index, entry in
                                row(entry, selected: index == model.selectedIndex)
                                    .id(entry.id)
                                    .onTapGesture { onPick(entry) }
                            }
                        }
                        .padding(8)
                    }
                    .onChange(of: model.selectedIndex) { _, newValue in
                        let list = model.filtered
                        if newValue >= 0, newValue < list.count {
                            withAnimation(.easeOut(duration: 0.1)) {
                                proxy.scrollTo(list[newValue].id, anchor: .center)
                            }
                        }
                    }
                }
            }

            Rectangle().fill(Design.hairline).frame(height: 1)

            HStack(spacing: 10) {
                hint("↑↓", L("выбор"))
                hint("↵", L("вставить"))
                hint("esc", L("закрыть"))
                Spacer()
                if !AXIsProcessTrusted() {
                    Text(L("Без Универсального доступа только копирует"))
                        .font(.system(size: 10))
                        .foregroundStyle(Design.amber)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .frame(width: 460, height: 520)
        .background(Design.glassBackground(radius: 20))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { searchFocused = true }
        }
    }

    private func row(_ entry: ClipboardEntry, selected: Bool) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 1)
                .fill(Design.ice)
                .frame(width: 2, height: 30)
                .opacity(selected ? 1 : 0.62)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.displayPreview.replacingOccurrences(of: "\n", with: " "))
                    .lineLimit(1)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Design.textPrimary)
                if entry.kind == .image, let ocr = entry.ocrText, !ocr.isEmpty {
                    Text(ocr.replacingOccurrences(of: "\n", with: " "))
                        .lineLimit(1)
                        .font(.system(size: 11))
                        .foregroundStyle(Design.textMuted)
                }
                Text(LDate(entry.date, .dateTime.hour().minute()))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Design.textFaint)
            }
            Spacer(minLength: 6)
            if entry.pinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(Design.soft)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(selected ? Design.raised : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(selected ? Design.hairline : Color.clear, lineWidth: 0.75)
        )
        .contentShape(Rectangle())
    }

    private func hint(_ key: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            Design.kbd(key)
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(Design.textFaint)
        }
    }
}

/// Панель, которая может стать key-окном без заголовка (для ввода в поиск).
private final class PickerPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// Показывает плавающий пикер буфера по горячей клавише (как Maccy):
/// поиск, ↑↓, Enter — вставить в предыдущее приложение, Esc — закрыть.
@MainActor
final class ClipboardPickerController {
    static let shared = ClipboardPickerController()

    private var panel: PickerPanel?
    private var hosting: NSHostingView<ClipboardPickerView>?
    private var model: ClipboardPickerModel?
    private var keyMonitor: Any?
    private var resignObserver: NSObjectProtocol?
    private weak var previousApp: NSRunningApplication?

    private init() {}

    var isVisible: Bool { panel?.isVisible ?? false }

    func show(manager: ClipboardManager) {
        // Повторное нажатие хоткея закрывает пикер.
        if isVisible {
            hide()
            return
        }
        previousApp = NSWorkspace.shared.frontmostApplication

        let model = ClipboardPickerModel(manager: manager)
        let view = ClipboardPickerView(model: model) { [weak self] entry in
            self?.pick(entry, manager: manager)
        }
        let hosting = NSHostingView(rootView: view)
        hosting.translatesAutoresizingMaskIntoConstraints = false

        let panel = PickerPanel(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 520),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: true)
        panel.contentView = hosting
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        positionNearMouse(panel)
        let targetFrame = panel.frame

        self.panel = panel
        self.hosting = hosting
        self.model = model

        Design.animateWindowIn(panel, to: targetFrame)

        // Клик в другое приложение закрывает пикер.
        resignObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification, object: panel, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.hide() }
        }

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isVisible else { return event }
            switch event.keyCode {
            case 53: // Esc
                self.hide()
                return nil
            case 125: // ↓
                self.model?.move(1)
                return nil
            case 126: // ↑
                self.model?.move(-1)
                return nil
            case 36, 76: // Return / Enter
                if let entry = self.model?.selectedEntry() {
                    self.pick(entry, manager: manager)
                }
                return nil
            default:
                return event
            }
        }
    }

    func hide() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        if let resignObserver {
            NotificationCenter.default.removeObserver(resignObserver)
            self.resignObserver = nil
        }
        guard let panel else { return }
        self.panel = nil
        hosting = nil
        model = nil
        let targetFrame = panel.frame.offsetBy(dx: 0, dy: 8)
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.14
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
            panel.animator().setFrame(targetFrame, display: true)
        }, completionHandler: {
            Task { @MainActor in panel.orderOut(nil) }
        })
    }

    private func pick(_ entry: ClipboardEntry, manager: ClipboardManager) {
        hide()
        manager.restore(entry)
        // Возвращаем фокус приложению, из которого открыли пикер, и шлём ⌘V
        // (без Accessibility текст просто остаётся в буфере).
        if let previousApp {
            previousApp.activate()
        }
        PasteHelper.sendCommandV(delay: 0.18)
    }

    private func positionNearMouse(_ panel: NSPanel) {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main
        let visible = screen?.visibleFrame ?? .zero
        let width: CGFloat = 460
        let height: CGFloat = 520
        var x = mouse.x - width / 2
        var y = mouse.y - height / 2
        x = min(max(visible.minX + 10, x), visible.maxX - width - 10)
        y = min(max(visible.minY + 10, y), visible.maxY - height - 10)
        panel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
    }
}
