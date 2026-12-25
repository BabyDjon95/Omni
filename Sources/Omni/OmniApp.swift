import SwiftUI
import AppKit

enum SidebarItem: String, CaseIterable, Identifiable {
    case dictation, clipboard, screenshot
    var id: String { rawValue }
    var title: String {
        switch self {
        case .dictation: return L("Диктовка")
        case .clipboard: return L("Буфер")
        case .screenshot: return L("Скриншот")
        }
    }
    var subtitle: String {
        switch self {
        case .dictation: return L("Голос в текст")
        case .clipboard: return L("История копий")
        case .screenshot: return L("Захват и разметка")
        }
    }
    var icon: String {
        switch self {
        case .dictation: return "mic"
        case .clipboard: return "clipboard"
        case .screenshot: return "camera"
        }
    }
    var tint: Color {
        switch self {
        case .dictation: return Design.signal
        case .clipboard: return Design.mint
        case .screenshot: return Design.sky
        }
    }
}

/// Общая навигация: меню-бар и приложение переключают одну и ту же вкладку.
@MainActor
final class NavigationStore: ObservableObject {
    static let shared = NavigationStore()
    @Published var selection: SidebarItem = .dictation
    private init() {}
}

/// Держит приложение живым после закрытия главного окна: оно остаётся
/// в строке меню, а клик по иконке или Dock возвращает окно.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.appearance = NSAppearance(named: .darkAqua)
        // Фоновое menu-bar приложение: без иконки в Dock и Cmd+Tab,
        // но с работающим status item, горячими клавишами и окнами.
        NSApp.setActivationPolicy(.accessory)
        if OnboardingState.shared.isPresented {
            OnboardingState.shared.present()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        SystemAudioMuter.shared.unmute()
        LocalTranscriptionService.shared.shutdown()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            MenuBarController.shared.onOpenWindow?()
        }
        return true
    }
}

@main
struct OmniApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @StateObject private var settings: AppSettings
    @StateObject private var dictation: DictationEngine
    @StateObject private var clipboard: ClipboardManager
    @StateObject private var screenshots: ScreenshotService
    @StateObject private var navigation = NavigationStore.shared
    @StateObject private var onboarding = OnboardingState.shared
    @StateObject private var updates = UpdateService()
    @ObservedObject private var l10n = L10n.shared

    init() {
        let settings = AppSettings()
        let dictation = DictationEngine(settings: settings)
        let clipboard = ClipboardManager(settings: settings)
        let screenshots = ScreenshotService()
        // Индекс OCR сохранённых скриншотов нужен командной палитре сразу
        // после запуска, не только после открытия вкладки «Скриншот».
        ScreenshotIndexStore.shared.scan(directory: settings.screenshotSaveDirectoryURL)
        _settings = StateObject(wrappedValue: settings)
        _dictation = StateObject(wrappedValue: dictation)
        _clipboard = StateObject(wrappedValue: clipboard)
        _screenshots = StateObject(wrappedValue: screenshots)
        OnboardingState.shared.onPresent = {
            OnboardingWindowController.shared.show(
                settings: settings,
                dictation: dictation,
                screenshots: screenshots,
                onDone: { OnboardingState.shared.complete() })
        }
        // Меню-бар должен работать сразу после запуска, даже если главное
        // окно ещё не появлялось: держим сервисы и создаём status item здесь.
        MenuBarController.shared.configure(engine: dictation, clipboard: clipboard, settings: settings)
        MenuBarController.shared.onScreenshotRegion = { screenshots.beginRegionCapture() }
        MenuBarController.shared.onScreenshotFull = {
            Task { await screenshots.captureScreen() }
        }
        MenuBarController.shared.onOpenWindow = {
            NSApp.activate(ignoringOtherApps: true)
            NSApp.windows.first(where: { $0.title == "Omni" })?.makeKeyAndOrderFront(nil)
        }
        // Регистрируем хоткеи сразу при старте (не только onAppear окна),
        // чтобы они работали и до первого появления главного окна.
        // onTrigger выставим в onAppear окна — там self уже существует.
        DispatchQueue.main.async {
            HotKeyManager.shared.apply(bindings: settings.bindings)
        }
    }

    var body: some Scene {
        Window("Omni", id: "main") {
            VStack(spacing: 0) {
                studioHeader
                Group {
                    switch navigation.selection {
                    case .dictation:
                        DictationView(engine: dictation)
                    case .clipboard:
                        ClipboardView(manager: clipboard)
                    case .screenshot:
                        ScreenshotTabView(service: screenshots, settings: settings)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(minWidth: 1040, minHeight: 760)
            .background(Design.backgroundGradient)
            .onAppear {
                configureHotKeys()
                // Опрос буфера — на уровне приложения: история копирований
                // должна вестись и когда открыта другая вкладка.
                clipboard.startPolling()
                WidgetBridge.sync(dictation: dictation, clipboard: clipboard, settings: settings)
            }
            .onReceive(settings.$bindings) { bindings in
                HotKeyManager.shared.apply(bindings: bindings)
            }
            .onReceive(settings.$clipboardPollInterval) { interval in
                clipboard.stopPolling()
                clipboard.startPolling()
            }
            .onReceive(clipboard.$entries) { _ in
                WidgetBridge.sync(dictation: dictation, clipboard: clipboard, settings: settings)
            }
            .onReceive(dictation.history.$entries) { _ in
                WidgetBridge.sync(dictation: dictation, clipboard: clipboard, settings: settings)
            }
            .onReceive(l10n.$language) { _ in
                WidgetBridge.sync(dictation: dictation, clipboard: clipboard, settings: settings)
            }
        }
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) { }
            CommandMenu(L("Диктовка")) {
                Button(dictation.isRecording ? L("Остановить диктовку") : L("Начать диктовку")) {
                    DictationOverlayController.shared.show(engine: dictation)
                    dictation.handleHotKeyPress()
                }
                .keyboardShortcut("d", modifiers: [.command, .shift])
                Button(L("Вставить последний текст")) {
                    dictation.copyAndPaste()
                }
                .keyboardShortcut("v", modifiers: [.command, .option])
                .disabled(dictation.editableText.isEmpty)
                Divider()
                Button(L("Словарь брендов…")) {
                    navigation.selection = .dictation
                }
                Divider()
                Button(L("Командная палитра")) {
                    showCommandPalette()
                }
                .keyboardShortcut("k", modifiers: .command)
                Button(L("Онбординг и разрешения…")) {
                    showOnboarding()
                }
                Divider()
                Button(L("Проверить обновления…")) {
                    updates.checkForUpdates()
                }
            }
        }

        Settings {
            SettingsView(settings: settings, glossary: dictation.glossary, engine: dictation)
                .frame(minWidth: 620, minHeight: 620)
        }
    }

    private var studioHeader: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Spacer()
                Design.brandMark(size: 34)
                Text("Omni")
                    .font(.system(size: 26, weight: .light))
                    .foregroundStyle(Design.textPrimary)
                Spacer()
            }
            .overlay(alignment: .trailing) {
                Button { showSettingsWindow() } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Design.textMuted)
                        .frame(width: 32, height: 32)
                        .background(RoundedRectangle(cornerRadius: 9).fill(Design.raised))
                        .overlay(
                            RoundedRectangle(cornerRadius: 9)
                                .stroke(Design.hairline, lineWidth: 0.75))
                }
                .buttonStyle(.plain)
                .help(L("Настройки (⌘,)"))
            }
            HStack(spacing: 4) {
                ForEach(SidebarItem.allCases) { item in
                    studioTabButton(item)
                }
            }
            .padding(4)
            .background(Color.clear)
        }
        .padding(.horizontal, 24)
        .padding(.top, 14)
        .padding(.bottom, 14)
        .background(Color.clear)
    }

    private func studioTabButton(_ item: SidebarItem) -> some View {
        let selected = navigation.selection == item
        let weight: Font.Weight = selected ? .semibold : .medium
        let foreground = selected ? Design.textPrimary : Design.textMuted
        return Button { navigation.selection = item } label: {
            Text(item.title)
                .font(.system(size: 12, weight: weight))
                .foregroundStyle(foreground)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(selected ? Design.highlightFill : Color.clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func configureHotKeys() {
        dictation.onStop = {
            DictationOverlayController.shared.hide()
        }
        // Редактор открывается только для снимков, сделанных «в редактор».
        screenshots.onCaptured = { destination in
            guard destination == .editor else { return }
            ScreenshotEditorWindowController.shared.show(service: self.screenshots, settings: self.settings)
        }

        // Меню-бар: быстрый доступ ко всем действиям.
        MenuBarController.shared.configure(engine: dictation, clipboard: clipboard, settings: settings)
        MenuBarController.shared.onOpenWindow = { self.showMainWindow() }
        MenuBarController.shared.onOpenOnboarding = { self.showOnboarding() }
        MenuBarController.shared.onOpenPalette = { self.showCommandPalette() }
        MenuBarController.shared.onScreenshotRegion = { self.screenshots.beginRegionCapture() }
        MenuBarController.shared.onScreenshotFull = {
            Task { await self.screenshots.captureScreen() }
        }

        HotKeyManager.shared.onTrigger = { action in
            switch action {
            case .dictation:
                DictationOverlayController.shared.show(engine: self.dictation)
                self.dictation.handleHotKeyPress()
            case .screenshotRegionClipboard:
                self.screenshots.beginRegionCapture(destination: .clipboard)
            case .screenshotRegionEditor:
                self.screenshots.beginRegionCapture(destination: .editor)
            case .screenshotFullClipboard:
                Task { await self.screenshots.captureScreen(destination: .clipboard) }
            case .screenshotFullEditor:
                Task { await self.screenshots.captureScreen(destination: .editor) }
            case .clipboard:
                ClipboardPickerController.shared.show(manager: self.clipboard)
            case .palette:
                self.showCommandPalette()
            }
        }
    }

    private func showCommandPalette() {
        let callbacks = CommandPaletteCallbacks(
            openWindow: { self.showMainWindow() },
            openSettings: { self.showSettingsWindow() },
            openOnboarding: { self.showOnboarding() },
            openClipboardPicker: {
                ClipboardPickerController.shared.show(manager: self.clipboard)
            },
            openTab: { item in
                self.navigation.selection = item
                self.showMainWindow()
            },
            toggleDictation: {
                DictationOverlayController.shared.show(engine: self.dictation)
                self.dictation.handleHotKeyPress()
            },
            screenshotRegion: { self.screenshots.beginRegionCapture() },
            screenshotFull: {
                Task { await self.screenshots.captureScreen() }
            },
            quit: { NSApp.terminate(nil) })
        CommandPaletteController.shared.show(
            settings: settings,
            engine: dictation,
            clipboard: clipboard,
            callbacks: callbacks)
    }

    private func showOnboarding() {
        onboarding.present()
    }

    private func showMainWindow() {
        NSApp.activate(ignoringOtherApps: true)
        // Window-сцена одна: openWindow(id:) открывает её, если окно закрыто,
        // и поднимает существующее — второе окно не создаётся.
        openWindow(id: "main")
        if let window = NSApp.windows.first(where: { $0.title == "Omni" }) {
            window.makeKeyAndOrderFront(nil)
        }
    }

    private func showSettingsWindow() {
        NSApp.activate(ignoringOtherApps: true)
        openSettings()
    }
}
