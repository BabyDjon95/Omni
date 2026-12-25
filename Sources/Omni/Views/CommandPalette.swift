import SwiftUI
import AppKit
import Combine
import QuartzCore

struct CommandPaletteCallbacks {
    var openWindow: () -> Void = {}
    var openSettings: () -> Void = {}
    var openOnboarding: () -> Void = {}
    var openClipboardPicker: () -> Void = {}
    var openTab: (SidebarItem) -> Void = { _ in }
    var toggleDictation: () -> Void = {}
    var screenshotRegion: () -> Void = {}
    var screenshotFull: () -> Void = {}
    var quit: () -> Void = {}
}

struct CommandPaletteItem: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let icon: String
    let tint: Color
    let shortcut: String?
    let perform: () -> Void
}

@MainActor
final class CommandPaletteModel: ObservableObject {
    @Published var query = "" {
        didSet {
            selectedIndex = 0
            refresh()
        }
    }
    @Published var selectedIndex = 0
    @Published private(set) var items: [CommandPaletteItem] = []

    private let settings: AppSettings
    private let engine: DictationEngine
    private let clipboard: ClipboardManager
    private let callbacks: CommandPaletteCallbacks
    private var cancellables = Set<AnyCancellable>()

    init(settings: AppSettings,
         engine: DictationEngine,
         clipboard: ClipboardManager,
         callbacks: CommandPaletteCallbacks) {
        self.settings = settings
        self.engine = engine
        self.clipboard = clipboard
        self.callbacks = callbacks
        clipboard.$entries
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refresh() }
            .store(in: &cancellables)
        engine.history.$entries
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refresh() }
            .store(in: &cancellables)
        ScreenshotIndexStore.shared.$entries
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refresh() }
            .store(in: &cancellables)
        L10n.shared.$language
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refresh() }
            .store(in: &cancellables)
        refresh()
    }

    func move(_ delta: Int) {
        let count = items.count
        guard count > 0 else { return }
        selectedIndex = (selectedIndex + delta + count) % count
    }

    var selectedItem: CommandPaletteItem? {
        guard selectedIndex >= 0, selectedIndex < items.count else { return nil }
        return items[selectedIndex]
    }

    func performSelected() {
        selectedItem?.perform()
    }

    func refresh() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let actions = buildActions()
        var result: [CommandPaletteItem] = []

        if q.isEmpty {
            result.append(contentsOf: actions)
            result.append(contentsOf: recentItems(limit: 6))
        } else {
            let matchingActions = actions.filter {
                $0.title.localizedCaseInsensitiveContains(q)
                    || $0.subtitle.localizedCaseInsensitiveContains(q)
            }
            result.append(contentsOf: matchingActions)

            let docs = buildDocuments()
            let matches = SemanticSearchService.shared.search(q, documents: docs, limit: 18)
            for match in matches {
                if let item = item(for: match.document) {
                    result.append(item)
                }
            }
            // Если семантический поиск не дал результата по короткому запросу —
            // добавляем простые вхождения по подстроке.
            if result.isEmpty {
                result.append(contentsOf: lexicalItems(query: q, limit: 18))
            }
        }

        // Убираем дубли по id, сохраняя порядок.
        var seen = Set<String>()
        items = result.filter { seen.insert($0.id).inserted }
        if items.isEmpty { selectedIndex = 0 }
        else { selectedIndex = min(max(0, selectedIndex), items.count - 1) }
    }

    private func buildActions() -> [CommandPaletteItem] {
        let dictationTitle = engine.isRecording ? L("Остановить диктовку") : L("Начать диктовку")
        let dictationShortcut = settings.binding(for: .dictation)?.display
        var list: [CommandPaletteItem] = [
            CommandPaletteItem(
                id: "action.dictation",
                title: dictationTitle,
                subtitle: LF("Голос в текст · %@", dictationShortcut ?? "—"),
                icon: engine.isRecording ? "stop.fill" : "mic.fill",
                tint: Design.signal,
                shortcut: dictationShortcut,
                perform: { [weak self] in self?.callbacks.toggleDictation() }),
            CommandPaletteItem(
                id: "action.screenshot.region",
                title: L("Скриншот области"),
                subtitle: LF("Выделить область мышью · %@", settings.binding(for: .screenshotRegionEditor)?.display ?? "—"),
                icon: "viewfinder",
                tint: Design.sky,
                shortcut: settings.binding(for: .screenshotRegionEditor)?.display,
                perform: { [weak self] in self?.callbacks.screenshotRegion() }),
            CommandPaletteItem(
                id: "action.screenshot.full",
                title: L("Скриншот всего экрана"),
                subtitle: L("Снимок текущего дисплея"),
                icon: "photo.on.rectangle",
                tint: Design.sky,
                shortcut: nil,
                perform: { [weak self] in self?.callbacks.screenshotFull() }),
            CommandPaletteItem(
                id: "action.clipboard.picker",
                title: L("Быстрый выбор из буфера"),
                subtitle: LF("История копий · %@", settings.binding(for: .clipboard)?.display ?? "—"),
                icon: "doc.on.doc",
                tint: Design.mint,
                shortcut: settings.binding(for: .clipboard)?.display,
                perform: { [weak self] in self?.callbacks.openClipboardPicker() }),
            CommandPaletteItem(
                id: "action.tab.dictation",
                title: L("Открыть вкладку «Диктовка»"),
                subtitle: L("История и словарь"),
                icon: "waveform",
                tint: Design.signal,
                shortcut: nil,
                perform: { [weak self] in self?.callbacks.openTab(.dictation) }),
            CommandPaletteItem(
                id: "action.tab.clipboard",
                title: L("Открыть вкладку «Буфер»"),
                subtitle: L("Все записи и поиск"),
                icon: "clipboard",
                tint: Design.mint,
                shortcut: nil,
                perform: { [weak self] in self?.callbacks.openTab(.clipboard) }),
            CommandPaletteItem(
                id: "action.tab.screenshot",
                title: L("Открыть вкладку «Скриншот»"),
                subtitle: L("Захват и редактор"),
                icon: "camera",
                tint: Design.sky,
                shortcut: nil,
                perform: { [weak self] in self?.callbacks.openTab(.screenshot) }),
            CommandPaletteItem(
                id: "action.onboarding",
                title: L("Онбординг и проверка разрешений"),
                subtitle: L("Мастер настройки и тестовая диктовка"),
                icon: "checklist",
                tint: Design.amber,
                shortcut: nil,
                perform: { [weak self] in self?.callbacks.openOnboarding() }),
            CommandPaletteItem(
                id: "action.settings",
                title: L("Настройки"),
                subtitle: L("Горячие клавиши, диктовка, система"),
                icon: "gearshape",
                tint: Design.textMuted,
                shortcut: "⌘,",
                perform: { [weak self] in self?.callbacks.openSettings() }),
            CommandPaletteItem(
                id: "action.quit",
                title: L("Выйти из Omni"),
                subtitle: L("Завершить приложение"),
                icon: "power",
                tint: Design.danger,
                shortcut: "⌘Q",
                perform: { [weak self] in self?.callbacks.quit() }),
        ]
        if let palette = settings.binding(for: .palette) {
            list.insert(CommandPaletteItem(
                id: "action.window",
                title: L("Открыть главное окно"),
                subtitle: L("Вернуться к Omni · ⌘K внутри приложения"),
                icon: "macwindow",
                tint: Design.textMuted,
                shortcut: palette.display,
                perform: { [weak self] in self?.callbacks.openWindow() }), at: 0)
        }
        return list
    }

    private func buildDocuments() -> [SemanticDocument] {
        var docs: [SemanticDocument] = []
        for entry in clipboard.entries {
            switch entry.kind {
            case .text:
                docs.append(SemanticDocument(
                    id: "clip.\(entry.id.uuidString)",
                    text: entry.textPreview,
                    date: entry.date,
                    source: .clipboard))
            case .image:
                if let ocr = entry.ocrText, !ocr.isEmpty {
                    docs.append(SemanticDocument(
                        id: "clip.\(entry.id.uuidString)",
                        text: ocr,
                        date: entry.date,
                        source: .clipboard))
                }
            }
        }
        for entry in engine.history.entries {
            docs.append(SemanticDocument(
                id: "dict.\(entry.id.uuidString)",
                text: entry.text,
                date: entry.date,
                source: .dictation))
        }
        for entry in ScreenshotIndexStore.shared.entries {
            docs.append(SemanticDocument(
                id: "shot.\(entry.id.uuidString)",
                text: entry.text.isEmpty ? entry.fileName : entry.text + " " + entry.fileName,
                date: entry.createdAt,
                source: .screenshot))
        }
        return docs
    }

    private func recentItems(limit: Int) -> [CommandPaletteItem] {
        var result: [CommandPaletteItem] = []
        for entry in clipboard.entries.prefix(limit) where entry.kind == .text {
            if let item = item(for: SemanticDocument(
                id: "clip.\(entry.id.uuidString)",
                text: entry.textPreview,
                date: entry.date,
                source: .clipboard)) {
                result.append(item)
            }
        }
        for entry in engine.history.entries.prefix(limit) {
            if let item = item(for: SemanticDocument(
                id: "dict.\(entry.id.uuidString)",
                text: entry.text,
                date: entry.date,
                source: .dictation)) {
                result.append(item)
            }
        }
        return result
    }

    private func lexicalItems(query: String, limit: Int) -> [CommandPaletteItem] {
        let docs = buildDocuments().filter { $0.text.localizedCaseInsensitiveContains(query) }
        return docs.prefix(limit).compactMap { item(for: $0) }
    }

    private func item(for document: SemanticDocument) -> CommandPaletteItem? {
        switch document.source {
        case .clipboard:
            guard let entry = clipboard.entries.first(where: { "clip.\($0.id.uuidString)" == document.id }) else {
                return nil
            }
            let title: String
            if entry.kind == .image, let ocr = entry.ocrText, !ocr.isEmpty {
                title = String(ocr.replacingOccurrences(of: "\n", with: " ").prefix(80))
            } else {
                title = entry.displayPreview.replacingOccurrences(of: "\n", with: " ")
            }
            return CommandPaletteItem(
                id: document.id,
                title: title,
                subtitle: "\(entry.kind == .image ? L("Фото") : L("Буфер")) · \(LDate(entry.date, .dateTime.hour().minute()))",
                icon: entry.pinned ? "pin.fill" : (entry.kind == .image ? "photo" : "doc.on.doc"),
                tint: Design.mint,
                shortcut: nil,
                perform: { [weak self] in
                    guard let self else { return }
                    self.clipboard.restore(entry)
                    self.pasteAfterActivation()
                })
        case .dictation:
            guard let entry = engine.history.entries.first(where: { "dict.\($0.id.uuidString)" == document.id }) else {
                return nil
            }
            return CommandPaletteItem(
                id: document.id,
                title: entry.text.replacingOccurrences(of: "\n", with: " "),
                subtitle: LF("Диктовка · %@", LDate(entry.date, .dateTime.hour().minute())),
                icon: "waveform",
                tint: Design.signal,
                shortcut: nil,
                perform: { [weak self] in
                    PasteHelper.copy(entry.text)
                    self?.pasteAfterActivation()
                })
        case .screenshot:
            guard let entry = ScreenshotIndexStore.shared.entries.first(where: { "shot.\($0.id.uuidString)" == document.id }) else {
                return nil
            }
            let title = entry.text.isEmpty
                ? entry.fileName
                : String(entry.text.replacingOccurrences(of: "\n", with: " ").prefix(80))
            return CommandPaletteItem(
                id: document.id,
                title: title,
                subtitle: LF("Скриншот · %@ · %@", entry.fileName, LDate(entry.createdAt, .dateTime.day().month().hour().minute())),
                icon: "photo",
                tint: Design.sky,
                shortcut: nil,
                perform: { [weak self] in
                    guard let self, let image = NSImage(contentsOf: entry.url) else { return }
                    ScreenshotEditorWindowController.shared.show(image: image, settings: self.settings)
                })
        }
    }

    private func pasteAfterActivation() {
        CommandPaletteController.shared.activatePreviousAppAndPaste()
    }
}

struct CommandPaletteView: View {
    @ObservedObject var model: CommandPaletteModel
    @ObservedObject private var l10n = L10n.shared
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "command")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Design.signal)
                TextField(L("Команда или поиск по буферу, диктовкам и скриншотам…"), text: $model.query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .foregroundStyle(Design.textPrimary)
                    .focused($searchFocused)
                if !model.query.isEmpty {
                    Button {
                        model.query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(Design.textFaint)
                    }
                    .buttonStyle(.plain)
                }
                Design.chip(SemanticSearchService.shared.isSemanticAvailable ? "NLEmbedding" : L("Поиск"),
                            icon: "sparkle", tint: Design.mint)
            }
            .padding(.horizontal, 16)
            .frame(height: 52)
            .background(Design.raised.opacity(0.6))

            Rectangle().fill(Design.hairline).frame(height: 1)

            if model.items.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 26, weight: .medium))
                        .foregroundStyle(Design.textFaint)
                    Text(L("Ничего не найдено"))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Design.textMuted)
                    Text(L("Попробуйте другое слово или команду"))
                        .font(.system(size: 11))
                        .foregroundStyle(Design.textFaint)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(Array(model.items.enumerated()), id: \.element.id) { index, item in
                                row(item, selected: index == model.selectedIndex)
                                    .id(item.id)
                                    .onTapGesture {
                                        model.selectedIndex = index
                                        model.performSelected()
                                    }
                            }
                        }
                        .padding(8)
                    }
                    .onChange(of: model.selectedIndex) { _, newValue in
                        guard newValue >= 0, newValue < model.items.count else { return }
                        withAnimation(.easeOut(duration: 0.1)) {
                            proxy.scrollTo(model.items[newValue].id, anchor: .center)
                        }
                    }
                }
            }

            Rectangle().fill(Design.hairline).frame(height: 1)

            HStack(spacing: 10) {
                hint("↑↓", L("выбор"))
                hint("↵", L("выполнить"))
                hint("esc", L("закрыть"))
                Spacer()
                Text(L("⌘K — открыть · ⌥⌘K — из любого приложения"))
                    .font(.system(size: 10))
                    .foregroundStyle(Design.textFaint)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
        }
        .frame(width: 600, height: 540)
        .background(Design.glassBackground(radius: 22))
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .shadow(color: .black.opacity(0.35), radius: 24, x: 0, y: 14)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { searchFocused = true }
        }
    }

    private func row(_ item: CommandPaletteItem, selected: Bool) -> some View {
        HStack(spacing: 10) {
            Design.iconBadge(item.icon, tint: item.tint, size: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .lineLimit(1)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Design.textPrimary)
                Text(item.subtitle)
                    .lineLimit(1)
                    .font(.system(size: 11))
                    .foregroundStyle(Design.textFaint)
            }
            Spacer(minLength: 8)
            if let shortcut = item.shortcut {
                Design.kbd(shortcut)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 11)
                .fill(selected ? Design.raised : Color.clear))
        .overlay(
            RoundedRectangle(cornerRadius: 11)
                .stroke(selected ? Design.hairline : Color.clear, lineWidth: 0.75))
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

private final class CommandPalettePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

@MainActor
final class CommandPaletteController {
    static let shared = CommandPaletteController()

    private var panel: CommandPalettePanel?
    private var hosting: NSHostingView<CommandPaletteView>?
    private var model: CommandPaletteModel?
    private var keyMonitor: Any?
    private var resignObserver: NSObjectProtocol?
    private weak var previousApp: NSRunningApplication?

    private init() {}

    var isVisible: Bool { panel?.isVisible ?? false }

    func show(settings: AppSettings,
              engine: DictationEngine,
              clipboard: ClipboardManager,
              callbacks: CommandPaletteCallbacks) {
        if isVisible {
            hide()
            return
        }
        previousApp = NSWorkspace.shared.frontmostApplication

        let model = CommandPaletteModel(
            settings: settings, engine: engine, clipboard: clipboard, callbacks: callbacks)
        let view = CommandPaletteView(model: model)
        let hosting = NSHostingView(rootView: view)
        hosting.translatesAutoresizingMaskIntoConstraints = false

        let panel = CommandPalettePanel(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 540),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: true)
        panel.contentView = hosting
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.becomesKeyOnlyIfNeeded = false
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        center(panel)
        let targetFrame = panel.frame

        self.panel = panel
        self.hosting = hosting
        self.model = model

        Design.animateWindowIn(panel, to: targetFrame, activateApp: true)

        // Активация приложения может на мгновение снять key-статус с панели.
        // Вешаем наблюдатели после того, как панель станет key-окном.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self, weak panel] in
            guard let self, let panel, self.panel === panel else { return }
            self.resignObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didResignKeyNotification, object: panel, queue: .main
            ) { [weak self] _ in
                Task { @MainActor in self?.hide() }
            }

            self.keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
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
                    self.performSelected()
                    return nil
                default:
                    if event.modifierFlags.contains(.command), event.charactersIgnoringModifiers?.lowercased() == "k" {
                        self.hide()
                        return nil
                    }
                    return event
                }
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
            context.duration = 0.16
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
            panel.animator().setFrame(targetFrame, display: true)
        }, completionHandler: {
            Task { @MainActor in panel.orderOut(nil) }
        })
    }

    private func performSelected() {
        guard let model else { return }
        let item = model.selectedItem
        hide()
        item?.perform()
    }

    /// После выбора записи из буфера/истории возвращаем фокус приложению,
    /// из которого открыли палитру, и вставляем текст через буфер.
    func activatePreviousAppAndPaste() {
        if let previousApp {
            previousApp.activate()
        }
        PasteHelper.sendCommandV(delay: 0.18)
    }

    private func center(_ panel: NSPanel) {
        let screen = NSScreen.main?.visibleFrame ?? NSScreen.main?.frame ?? .zero
        let width: CGFloat = 600
        let height: CGFloat = 540
        let x = screen.midX - width / 2
        let y = screen.midY - height / 2
        panel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
    }
}
