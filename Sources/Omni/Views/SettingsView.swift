import SwiftUI
import AppKit

struct HotKeyRecorderButton: View {
    let binding: HotKeyBinding
    let onRecord: (HotKeyBinding) -> Void

    @ObservedObject private var l10n = L10n.shared
    @State private var isRecording = false
    @State private var monitor: Any?

    /// Состояние записи: какие модификаторы сейчас зажаты и какие вообще
    /// нажимались за текущее удержание (нужно, чтобы отличить одиночный
    /// модификатор от начала сочетания).
    private final class RecorderState {
        var heldModifiers: Set<UInt32> = []
        var everPressedModifiers: Set<UInt32> = []
    }

    var body: some View {
        HStack(spacing: 6) {
            Button(action: startRecording) {
                Text(isRecording ? L("Нажмите клавишу…") : binding.display)
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(isRecording ? Design.accent : Design.textPrimary)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(isRecording ? Design.accent.opacity(0.14) : Design.raised))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(isRecording ? Design.accent : Design.hairline, lineWidth: 0.75))
            }
            .buttonStyle(.plain)
        }
        .onDisappear { stopMonitor() }
    }

    private func startRecording() {
        guard !isRecording else { return }
        isRecording = true
        HotKeyManager.isSuspended = true
        let state = RecorderState()
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { event in
            if event.type == .flagsChanged {
                let code = UInt32(event.keyCode)
                guard KeyBindingDisplay.modifierKeyCodes.contains(code) else { return event }
                let flag = Self.nsModifierFlag(for: code)
                let flagPresent = !flag.isEmpty && event.modifierFlags.contains(flag)
                let hardwareDown = CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(code))
                let wasDown = state.heldModifiers.contains(code)
                if hardwareDown || (flagPresent && !wasDown) {
                    // Нажатие модификатора — НЕ фиксируем сразу: пользователь
                    // может начать сочетание (⌥⌘4). Ждём клавишу или отпускание.
                    state.heldModifiers.insert(code)
                    state.everPressedModifiers.insert(code)
                    return nil
                }
                guard wasDown else { return nil }
                state.heldModifiers.remove(code)
                guard state.heldModifiers.isEmpty else { return nil }
                let pressed = state.everPressedModifiers
                state.everPressedModifiers.removeAll()
                // Отпустили ровно один модификатор, не нажав клавишу —
                // это одиночная привязка (правый ⌘ и т.п.).
                if pressed.count == 1, let only = pressed.first {
                    finish(HotKeyBinding(action: binding.action, keyCode: only, modifiers: 0))
                }
                // Несколько модификаторов без клавиши — не привязка, ждём дальше.
                return nil
            }
            guard event.keyCode != 53 else {
                stopMonitor()
                isRecording = false
                return nil
            }
            let mods = Self.carbonModifiers(from: event.modifierFlags)
            finish(HotKeyBinding(action: binding.action,
                                 keyCode: UInt32(event.keyCode),
                                 modifiers: mods))
            return nil
        }
    }

    private func finish(_ newBinding: HotKeyBinding) {
        stopMonitor()
        isRecording = false
        onRecord(newBinding)
    }

    private func stopMonitor() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        HotKeyManager.isSuspended = false
    }

    private static func nsModifierFlag(for code: UInt32) -> NSEvent.ModifierFlags {
        switch code {
        case 54, 55: return .command
        case 56, 60: return .shift
        case 58, 61: return .option
        case 59, 62: return .control
        case 63: return .function
        default: return []
        }
    }

    private static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var mods: UInt32 = 0
        if flags.contains(.control) { mods |= 4096 }
        if flags.contains(.option) { mods |= 2048 }
        if flags.contains(.shift) { mods |= 512 }
        if flags.contains(.command) { mods |= 256 }
        return mods
    }
}

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var glossary: GlossaryStore
    @ObservedObject private var models = ModelManager.shared
    @ObservedObject private var l10n = L10n.shared
    @State private var isAccessibilityTrusted = AXIsProcessTrusted()
    @State private var copiedSupportAddress = false

    private static let supportUSDTAddress = "TYxqG3D8a9diVj7omjuUaqahC6MgP3Pr6Q"
    private static let supportURL = URL(string: "https://github.com/BabyDjon95/Omni")!
    private static let bugReportURL = URL(string: "https://github.com/BabyDjon95/Omni/issues/new?template=bug_report.yml")!
    private static let featureRequestURL = URL(string: "https://github.com/BabyDjon95/Omni/issues/new?template=feature_request.yml")!
    var engine: DictationEngine?
    var onBack: (() -> Void)? = nil

    private static let locales: [(id: String, label: String)] = [
        ("ru-RU", "Русский"),
        ("en-US", "English (US)"),
        ("en-GB", "English (UK)"),
        ("de-DE", "Deutsch"),
        ("fr-FR", "Français"),
        ("es-ES", "Español"),
    ]

    private var hasConflicts: Bool {
        let combos = settings.bindings.map { "\($0.keyCode)-\($0.modifiers)" }
        return Set(combos).count != combos.count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .top, spacing: 12) {
                    if let onBack {
                        Button(action: onBack) {
                            HStack(spacing: 5) {
                                Image(systemName: "chevron.left")
                                    .font(.system(size: 12, weight: .semibold))
                                Text(L("Назад"))
                                    .font(.system(size: 12, weight: .medium))
                            }
                            .foregroundStyle(Design.textPrimary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: 9)
                                    .fill(Design.highlightFillSoft))
                        }
                        .buttonStyle(.plain)
                        .help(L("Вернуться в меню"))
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        Text(L("Настройки"))
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundStyle(Design.textPrimary)
                        Text(L("Горячие клавиши, диктовка и система."))
                            .font(.system(size: 13))
                            .foregroundStyle(Design.textMuted)
                    }
                    Spacer(minLength: 0)
                }

                languageSection
                hotkeysSection
                dictationSection
                modelSection
                clipboardSection
                screenshotSection
                supportSection
                systemSection

                HStack {
                    Spacer()
                    Button(L("Сбросить все настройки")) { settings.reset() }
                        .buttonStyle(Design.SecondaryButtonStyle())
                }
            }
            .padding(28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Design.backgroundGradient)
        .frame(width: 660)
        .onAppear { isAccessibilityTrusted = AXIsProcessTrusted() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            isAccessibilityTrusted = AXIsProcessTrusted()
        }
    }

    private var languageSection: some View {
        section(L("Язык")) {
            pickerRow(L("Язык интерфейса")) {
                Picker("", selection: $l10n.language) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.displayName).tag(lang)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 190, alignment: .trailing)
            }
        }
    }

    private var hotkeysSection: some View {
        section(L("Горячие клавиши")) {
            ForEach(HotKeyAction.allCases) { action in
                if let binding = settings.binding(for: action) {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(action.title)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(Design.textPrimary)
                            Text(actionHint(action))
                                .font(.system(size: 11))
                                .foregroundStyle(Design.textFaint)
                        }
                        Spacer(minLength: 12)
                        if action == .dictation, let engine {
                            Button(L("Проверить")) {
                                DictationOverlayController.shared.show(engine: engine)
                                engine.toggle()
                            }
                            .buttonStyle(Design.GhostButtonStyle())
                        }
                        HotKeyRecorderButton(binding: binding) { newBinding in
                            settings.setBinding(newBinding)
                        }
                    }
                    .padding(.vertical, 9)
                    if action != HotKeyAction.allCases.last {
                        divider
                    }
                }
            }
            if hasConflicts {
                divider
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(Design.amber)
                    Text(L("Одинаковые комбинации у нескольких действий — сработает только первое."))
                        .font(.system(size: 11))
                        .foregroundStyle(Design.amber)
                }
                .padding(.top, 10)
            }
            if settings.bindings.contains(where: { $0.isModifierOnly }), !AXIsProcessTrusted() {
                divider
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(Design.amber)
                    Text(L("Одиночная клавиша (⌘/⌥/⌃/⇧/fn) работает глобально только с разрешением «Универсальный доступ»: Системные настройки → Конфиденциальность и безопасность → Универсальный доступ."))
                        .font(.system(size: 11))
                        .foregroundStyle(Design.amber)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 10)
            }
            divider
            HStack {
                Text(L("Сбросить привязки"))
                    .font(.system(size: 13))
                    .foregroundStyle(Design.textPrimary)
                Spacer()
                Button(L("По умолчанию")) { settings.resetBindings() }
                    .buttonStyle(Design.SecondaryButtonStyle())
            }
            .padding(.vertical, 9)
        }
    }

    private var dictationSection: some View {
        section(L("Диктовка")) {
            pickerRow(L("Режим диктовки")) {
                Picker("", selection: $settings.dictationActivation) {
                    ForEach(ShortcutActivation.allCases) { mode in
                        Text(mode == .toggle ? L("Вкл/выкл") : L("Рация")).tag(mode)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 190, alignment: .trailing)
            }
            Text(settings.dictationActivation.detail)
                .font(.system(size: 11))
                .foregroundStyle(Design.textFaint)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 9)
            divider
            pickerRow(L("Язык распознавания")) {
                Picker("", selection: $settings.localeIdentifier) {
                    ForEach(Self.locales, id: \.id) { locale in
                        Text(locale.label).tag(locale.id)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 190, alignment: .trailing)
            }
            divider
            toggleRow(L("Вставлять текст сразу после остановки"), isOn: $settings.autoPasteOnStop)
            if settings.autoPasteOnStop && !isAccessibilityTrusted {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(Design.amber)
                    Text(L("Нет разрешения «Универсальный доступ» — текст останется в буфере."))
                        .font(.system(size: 11))
                        .foregroundStyle(Design.amber)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 6)
                    Button(L("Открыть доступ")) {
                        ActiveFieldService.requestAccessibilityPrompt()
                        ActiveFieldService.openAccessibilitySettings()
                    }
                    .buttonStyle(Design.SecondaryButtonStyle())
                }
                .padding(.vertical, 8)
            }
            divider
            toggleRow(L("Заглушать звук системы на время диктовки"), isOn: $settings.muteOtherAudio)
            divider
            toggleRow(L("Авто-пунктуация"), isOn: $glossary.autoPunctuation)
        }
    }

    private var modelSection: some View {
        section(L("Модель диктовки")) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(currentModelTitle)
                        .font(.system(size: 13))
                        .foregroundStyle(Design.textPrimary)
                    Text(currentModelDetail)
                        .font(.system(size: 11))
                        .foregroundStyle(Design.textFaint)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                Button(L("Изменить")) { OnboardingState.shared.present() }
                    .buttonStyle(Design.SecondaryButtonStyle())
            }
            .padding(.vertical, 9)
        }
    }

    private var currentModelTitle: String {
        if let model = ModelCatalog.model(id: settings.selectedModelID) {
            return model.name
        }
        return L("Системное распознавание Apple")
    }

    private var currentModelDetail: String {
        guard let model = ModelCatalog.model(id: settings.selectedModelID) else {
            return L("Модель не выбрана — диктовка работает на SFSpeechRecognizer.")
        }
        switch models.state(for: model) {
        case .installed:
            return LF("Установлена · %@ · диктовка идёт локально", model.sizeText)
        case .downloading(let progress):
            return LF("Скачивается: %d%%", Int((progress.fraction * 100).rounded()))
        case .verifying:
            return L("Проверяем файл…")
        case .failed(let message):
            return message
        case .idle:
            return LF("Не скачана · %@ — откройте мастер и скачайте модель", model.sizeText)
        }
    }

    private var clipboardSection: some View {
        section(L("Буфер обмена")) {
            HStack {
                Text(L("Максимум записей"))
                    .font(.system(size: 13))
                    .foregroundStyle(Design.textPrimary)
                Spacer()
                Stepper("\(settings.clipboardMaxEntries)",
                        value: $settings.clipboardMaxEntries, in: 10...500, step: 10)
                    .font(.system(size: 12))
            }
            .padding(.vertical, 9)
            divider
            HStack {
                Text(L("Интервал проверки"))
                    .font(.system(size: 13))
                    .foregroundStyle(Design.textPrimary)
                Spacer()
                Stepper(LF("%.1f с", settings.clipboardPollInterval),
                        value: $settings.clipboardPollInterval, in: 0.2...5.0, step: 0.1)
                    .font(.system(size: 12))
            }
            .padding(.vertical, 9)
        }
    }

    private var screenshotSection: some View {
        section(L("Скриншоты")) {
            ScreenshotSaveLocationRow(settings: settings)
                .padding(.vertical, 9)
        }
    }

    private var supportSection: some View {
        section(L("Поддержать проект")) {
            VStack(alignment: .leading, spacing: 3) {
                Text(L("Если Omni вам пригодился, спасибо можно отправить донатом:"))
                    .font(.system(size: 13))
                    .foregroundStyle(Design.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(L("USDT · сеть TRON (TRC20)"))
                    .font(.system(size: 11))
                    .foregroundStyle(Design.textFaint)
            }
            .padding(.top, 9)
            .padding(.bottom, 6)
            HStack(spacing: 8) {
                Text(Self.supportUSDTAddress)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(Design.textPrimary)
                    .textSelection(.enabled)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 8)
                Button(copiedSupportAddress ? L("Скопировано") : L("Скопировать адрес")) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(Self.supportUSDTAddress, forType: .string)
                    copiedSupportAddress = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        copiedSupportAddress = false
                    }
                }
                .buttonStyle(Design.SecondaryButtonStyle())
            }
            .padding(.bottom, 9)
            divider
            HStack {
                Text(L("Исходный код и релизы"))
                    .font(.system(size: 13))
                    .foregroundStyle(Design.textPrimary)
                Spacer()
                Button(L("Открыть GitHub")) {
                    NSWorkspace.shared.open(Self.supportURL)
                }
                .buttonStyle(Design.SecondaryButtonStyle())
            }
            .padding(.vertical, 9)
            divider
            VStack(alignment: .leading, spacing: 6) {
                Text(L("Обратная связь"))
                    .font(.system(size: 13))
                    .foregroundStyle(Design.textPrimary)
                Text(L("Нашли ошибку или есть идея? Напишите на GitHub — это помогает развитию Omni."))
                    .font(.system(size: 11))
                    .foregroundStyle(Design.textFaint)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Button(L("Сообщить об ошибке")) {
                        NSWorkspace.shared.open(Self.bugReportURL)
                    }
                    .buttonStyle(Design.SecondaryButtonStyle())
                    Button(L("Предложить идею")) {
                        NSWorkspace.shared.open(Self.featureRequestURL)
                    }
                    .buttonStyle(Design.SecondaryButtonStyle())
                }
                .padding(.top, 2)
            }
            .padding(.vertical, 9)
        }
    }

    private var systemSection: some View {
        section(L("Система")) {
            toggleRow(L("Запускать Omni при входе в систему"), isOn: $settings.launchAtLogin)
            divider
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Онбординг и разрешения"))
                        .font(.system(size: 13))
                        .foregroundStyle(Design.textPrimary)
                    Text(L("Повторить мастер настройки и тестовую диктовку"))
                        .font(.system(size: 11))
                        .foregroundStyle(Design.textFaint)
                }
                Spacer()
                Button(L("Открыть")) { OnboardingState.shared.present() }
                    .buttonStyle(Design.SecondaryButtonStyle())
            }
            .padding(.vertical, 9)
            if let error = settings.launchAtLoginError {
                divider
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(Design.amber)
                    Text(LF("Не удалось изменить автозапуск: %@", String(describing: error)))
                        .font(.system(size: 11))
                        .foregroundStyle(Design.amber)
                }
                .padding(.top, 8)
            }
        }
    }

    private func section<Content: View>(_ title: String,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Design.textMuted)
            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16).fill(Design.panel))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Design.hairline, lineWidth: 0.75))
        }
    }

    private var divider: some View {
        Rectangle().fill(Design.hairline).frame(height: 1)
    }

    private func pickerRow<Content: View>(_ title: String,
                                          @ViewBuilder trailing: () -> Content) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 13))
                .foregroundStyle(Design.textPrimary)
            Spacer()
            trailing()
        }
        .padding(.vertical, 9)
    }

    private func toggleRow(_ title: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 13))
                .foregroundStyle(Design.textPrimary)
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(Design.soft)
        }
        .padding(.vertical, 9)
    }

    private func actionHint(_ action: HotKeyAction) -> String {
        switch action {
        case .dictation: return L("Вкл/выкл запись по нажатию")
        case .screenshotRegionClipboard: return L("Выделить область и сразу скопировать без редактора")
        case .screenshotRegionEditor: return L("Выделить область и открыть редактор")
        case .screenshotFullClipboard: return L("Снять весь экран и сразу скопировать без редактора")
        case .screenshotFullEditor: return L("Снять весь экран и открыть редактор")
        case .clipboard: return L("Открыть историю буфера")
        case .palette: return L("Поиск действий, буфера и истории")
        }
    }
}
