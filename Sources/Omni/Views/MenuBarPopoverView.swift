import SwiftUI

struct MenuBarActions {
    var toggleDictation: () -> Void = {}
    var screenshotRegion: () -> Void = {}
    var screenshotFull: () -> Void = {}
    var openClipboard: () -> Void = {}
    var openPalette: () -> Void = {}
    var openWindow: () -> Void = {}
    var openSettings: () -> Void = {}
    var openOnboarding: () -> Void = {}
    var quit: () -> Void = {}
}

/// Popover в строке меню: быстрый пульт без открытия главного окна.
struct MenuBarPopoverView: View {
    @ObservedObject var engine: DictationEngine
    @ObservedObject var clipboard: ClipboardManager
    let settings: AppSettings
    @ObservedObject private var l10n = L10n.shared
    let actions: MenuBarActions

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            Button {
                actions.toggleDictation()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: engine.isRecording ? "stop.fill" : "mic.fill")
                        .font(.system(size: 14, weight: .bold))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(engine.isRecording ? L("Остановить диктовку") : L("Начать диктовку"))
                            .font(.system(size: 14, weight: .semibold))
                        Text(engine.isRecording ? L("Идёт запись — говорите") : L("Голос в текст в любом приложении"))
                            .font(.system(size: 11))
                            .opacity(0.75)
                    }
                    Spacer()
                    if let binding = settings.binding(for: .dictation) {
                        Text(binding.display)
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(Color.black.opacity(0.18))
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                }
                .foregroundStyle(Design.signalInk)
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Design.accent))
            }
            .buttonStyle(.plain)

            HStack(spacing: 8) {
                quickButton(L("Область"), icon: "viewfinder", tint: Design.soft) {
                    actions.screenshotRegion()
                }
                quickButton(L("Весь экран"), icon: "photo.on.rectangle", tint: Design.soft) {
                    actions.screenshotFull()
                }
            }

            HStack(spacing: 8) {
                quickButton(L("Буфер"), icon: "doc.on.doc", tint: Design.soft) {
                    actions.openClipboard()
                }
                quickButton(L("Палитра"), icon: "command", tint: Design.soft) {
                    actions.openPalette()
                }
            }

            if !engine.history.entries.isEmpty {
                Rectangle().fill(Design.hairline).frame(height: 1)
                Text(L("Последние диктовки"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Design.textMuted)
                VStack(spacing: 2) {
                    ForEach(Array(engine.history.entries.prefix(3))) { entry in
                        Button {
                            PasteHelper.copy(entry.text)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "waveform")
                                    .font(.system(size: 11))
                                    .foregroundStyle(Design.signal)
                                Text(entry.text.replacingOccurrences(of: "\n", with: " "))
                                    .font(.system(size: 12))
                                    .foregroundStyle(Design.textPrimary)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                                Text(LDate(entry.date, .dateTime.hour().minute()))
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(Design.textFaint)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 8).fill(Design.raised.opacity(0.5)))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Rectangle().fill(Design.hairline).frame(height: 1)

            HStack(spacing: 8) {
                footerButton(L("Окно"), icon: "macwindow") { actions.openWindow() }
                footerButton(L("Настройки"), icon: "gearshape") { actions.openSettings() }
                footerButton(L("Мастер"), icon: "checklist") { actions.openOnboarding() }
                Spacer()
                Button {
                    actions.quit()
                } label: {
                    Image(systemName: "power")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Design.danger)
                        .frame(width: 28, height: 28)
                        .background(Design.danger.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .help(L("Выйти из Omni"))
            }
        }
        .padding(14)
        .frame(width: 320)
        .background(Design.glassBackground(radius: 18))
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    private var header: some View {
        HStack(spacing: 10) {
            Design.brandMark(size: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text("Omni")
                    .font(.system(size: 17, weight: .light))
                    .foregroundStyle(Design.textPrimary)
                Text(engine.isRecording ? L("Запись идёт") : L("Голос, буфер, скриншоты"))
                    .font(.system(size: 11))
                    .foregroundStyle(engine.isRecording ? Design.signal : Design.textFaint)
            }
            Spacer()
            if engine.isRecording {
                HStack(spacing: 5) {
                    Circle().fill(Design.signal).frame(width: 6, height: 6)
                    Text("REC")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(Design.signal)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Design.signal.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 7))
            }
        }
    }

    private func quickButton(_ title: String, icon: String, tint: Color,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Design.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10).fill(Design.raised.opacity(0.75)))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(Design.hairline, lineWidth: 0.75))
        }
        .buttonStyle(.plain)
    }

    private func footerButton(_ title: String, icon: String,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(Design.textMuted)
            .padding(.horizontal, 7)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8).fill(Design.raised.opacity(0.5)))
        }
        .buttonStyle(.plain)
    }
}

/// Встроенные настройки внутри popover меню-бара: та же панель,
/// что в основном окне, плюс стрелка «Назад» к пульту.
struct MenuBarSettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var glossary: GlossaryStore
    var engine: DictationEngine?
    let onBack: () -> Void

    var body: some View {
        SettingsView(settings: settings, glossary: glossary, engine: engine, onBack: onBack)
            .frame(width: 660, height: 700)
            .background(Design.backgroundGradient)
            .clipShape(RoundedRectangle(cornerRadius: 18))
    }
}

/// Встроенный буфер внутри popover меню-бара: список слева,
/// предпросмотр и действия справа, плюс стрелка «Назад».
struct MenuBarClipboardView: View {
    @ObservedObject var manager: ClipboardManager
    let onBack: () -> Void

    var body: some View {
        ClipboardView(manager: manager, onBack: onBack)
            .frame(width: 920, height: 700)
            .background(Design.backgroundGradient)
            .clipShape(RoundedRectangle(cornerRadius: 18))
    }
}
