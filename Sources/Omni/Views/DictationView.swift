import SwiftUI
import AppKit

struct DictationView: View {
    @ObservedObject var engine: DictationEngine
    @ObservedObject private var l10n = L10n.shared
    @State private var showGlossary = false
    @State private var isAccessibilityTrusted = AXIsProcessTrusted()

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                statusPanel

                if engine.authorizationStatus != .authorized {
                    Design.banner(L("Нужно разрешение на распознавание речи. Нажмите «Начать диктовку» или разрешите в Системных настройках → Конфиденциальность → Речь."), tint: Design.amber)
                }
                if !engine.micGranted && engine.authorizationStatus == .authorized {
                    Design.banner(L("Нет доступа к микрофону. Разрешите в Системных настройках → Конфиденциальность → Микрофон."), tint: Design.amber)
                }
                if engine.settings.autoPasteOnStop && !isAccessibilityTrusted {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "keyboard")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Design.amber)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(L("Для автовставки нужно разрешение «Универсальный доступ»: Системные настройки → Конфиденциальность и безопасность → Универсальный доступ → Omni."))
                                .font(.system(size: 12))
                                .foregroundStyle(Design.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                            Button(L("Открыть доступ")) {
                                ActiveFieldService.requestAccessibilityPrompt()
                                ActiveFieldService.openAccessibilitySettings()
                            }
                            .buttonStyle(Design.SecondaryButtonStyle())
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Design.amber.opacity(0.10))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Design.amber.opacity(0.24), lineWidth: 0.75))
                }
                if let error = engine.errorMessage {
                    Design.banner(error, tint: Design.danger)
                }

                transcriptPanel

                HStack(spacing: 10) {
                    Toggle(L("Пунктуация"), isOn: $engine.glossary.autoPunctuation)
                        .toggleStyle(.switch)
                        .tint(Design.soft)
                        .font(.system(size: 12))
                        .foregroundStyle(Design.textMuted)
                    Button(L("Словарь брендов")) { showGlossary = true }
                        .buttonStyle(Design.SecondaryButtonStyle())
                    Spacer()
                }
                .frame(maxWidth: 720)

                DictationHistoryView(store: engine.history)
                    .frame(maxWidth: 720)
            }
            .frame(maxWidth: 760)
            .padding(.horizontal, 32)
            .padding(.vertical, 28)
            .frame(maxWidth: .infinity)
        }
        .onAppear {
            isAccessibilityTrusted = AXIsProcessTrusted()
            Task { await engine.requestPermissions() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            isAccessibilityTrusted = AXIsProcessTrusted()
        }
        .sheet(isPresented: $showGlossary) { GlossaryView(store: engine.glossary) }
    }

    private var statusPanel: some View {
        VStack(spacing: 14) {
            Text(engine.isRecording ? L("Идёт запись…") : L("Готов к диктовке"))
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(Design.textPrimary)
            Text(engine.isRecording
                 ? L("Говорите — текст появится ниже. Отпустите клавишу или нажмите ещё раз.")
                 : L("Нажмите горячую клавишу в любом приложении — Omni вставит текст в активное поле."))
                .font(.system(size: 13))
                .foregroundStyle(Design.textMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 520)
            WaveformCanvas(level: engine.micLevel, isRecording: engine.isRecording)
                .frame(width: 280, height: 36)
            HStack(spacing: 8) {
                if let binding = engine.settings.binding(for: .dictation) {
                    Design.kbd(binding.display)
                }
                Text(L("в любом приложении"))
                    .font(.system(size: 11))
                    .foregroundStyle(Design.textFaint)
            }
            Button {
                DictationOverlayController.shared.show(engine: engine)
                engine.handleHotKeyPress()
            } label: {
                Label(engine.isRecording ? L("Остановить") : L("Начать диктовку"),
                      systemImage: engine.isRecording ? "stop.fill" : "mic.fill")
                    .lineLimit(1)
                    .fixedSize()
            }
            .buttonStyle(Design.PrimaryButtonStyle())
        }
        .padding(28)
        .frame(maxWidth: 560)
        .background(RoundedRectangle(cornerRadius: 24).fill(Design.panel))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(Design.hairline, lineWidth: 0.75))
        .animation(.easeInOut(duration: 0.2), value: engine.isRecording)
    }

    private var transcriptPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(L("Последняя расшифровка"))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Design.textPrimary)
                Spacer()
                Button(L("Копировать")) { engine.copyToClipboard() }
                    .buttonStyle(Design.GhostButtonStyle())
                    .disabled(engine.editableText.isEmpty)
                Button(L("Вставить")) { engine.copyAndPaste() }
                    .buttonStyle(Design.GhostButtonStyle())
                    .disabled(engine.editableText.isEmpty)
            }

            StudioTextArea(
                text: $engine.editableText,
                placeholder: L("Здесь появится распознанный текст…"),
                minHeight: 160)

            HStack(spacing: 8) {
                Text(LF("%d слов · %d символов · %d строк", wordCount, engine.editableText.count, lineCount))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Design.textFaint)
                Spacer()
                if engine.isRecording {
                    HStack(spacing: 6) {
                        Circle().fill(Design.accent).frame(width: 6, height: 6)
                        Text(L("Слушаю…"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Design.textMuted)
                    }
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20).fill(Design.panel))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Design.hairline, lineWidth: 0.75))
    }

    private var wordCount: Int {
        engine.editableText.split(whereSeparator: { $0.isWhitespace }).count
    }

    private var lineCount: Int {
        engine.editableText.isEmpty
            ? 0
            : engine.editableText.split(separator: "\n", omittingEmptySubsequences: false).count
    }
}

struct GlossaryView: View {
    @ObservedObject var store: GlossaryStore
    @ObservedObject private var l10n = L10n.shared
    @Environment(\.dismiss) private var dismiss
    @State private var spoken = ""
    @State private var written = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Design.brandMark(size: 36)
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("Словарь брендов и терминов"))
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Design.textPrimary)
                    Text(L("Как говорите → как пишется. Замена по целым словам."))
                        .font(.system(size: 12))
                        .foregroundStyle(Design.textMuted)
                }
            }

            HStack(spacing: 8) {
                TextField(L("Услышано"), text: $spoken)
                    .textFieldStyle(.roundedBorder)
                Image(systemName: "arrow.right")
                    .foregroundStyle(Design.textFaint)
                TextField(L("Пишется"), text: $written)
                    .textFieldStyle(.roundedBorder)
                Button(L("Добавить")) {
                    store.add(spoken: spoken, written: written)
                    spoken = ""
                    written = ""
                }
                .buttonStyle(Design.PrimaryButtonStyle())
                .disabled(spoken.isEmpty || written.isEmpty)
            }

            if store.replacements.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "character.book.closed")
                        .font(.system(size: 26))
                        .foregroundStyle(Design.textFaint)
                    Text(L("Словарь пуст"))
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Design.textPrimary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(store.replacements) { item in
                            HStack(spacing: 8) {
                                Text(item.spoken)
                                    .font(.system(size: 13))
                                    .foregroundStyle(Design.textMuted)
                                Spacer()
                                Image(systemName: "arrow.right")
                                    .font(.system(size: 11))
                                    .foregroundStyle(Design.textFaint)
                                Text(item.written)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(Design.textPrimary)
                                Button(action: { store.remove(item) }) {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(Design.textFaint)
                                        .frame(width: 24, height: 24)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Design.raised))
                        }
                    }
                }
                .frame(maxHeight: 260)
            }

            HStack {
                Text(LF("Слов в подсказке распознавателю: %d", store.contextualStrings.count))
                    .font(.system(size: 11))
                    .foregroundStyle(Design.textFaint)
                Spacer()
                Button(L("Готово")) { dismiss() }
                    .buttonStyle(Design.PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 520)
        .background(Design.backgroundGradient)
    }
}

struct DictationHistoryView: View {
    @ObservedObject var store: DictationHistoryStore
    @ObservedObject private var l10n = L10n.shared

    private var recent: [DictationHistoryEntry] {
        Array(store.entries.prefix(10))
    }

    var body: some View {
        if !store.entries.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text(L("История"))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Design.textPrimary)
                    Text("\(store.entries.count)")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Design.textMuted)
                    Spacer()
                    Button(L("Очистить")) { store.clear() }
                        .buttonStyle(Design.GhostButtonStyle())
                }
                ForEach(recent) { entry in
                    HStack(alignment: .top, spacing: 12) {
                        Text(LDate(entry.date, .dateTime.hour().minute()))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Design.textFaint)
                            .frame(width: 42, alignment: .leading)
                            .padding(.top, 2)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.text)
                                .font(.system(size: 13))
                                .foregroundStyle(Design.textPrimary)
                                .lineLimit(2)
                            Text(LF("%d слов · %d с", entry.wordCount, Int(entry.duration)))
                                .font(.system(size: 11))
                                .foregroundStyle(Design.textFaint)
                        }
                        Spacer(minLength: 8)
                        Button(L("Копировать")) { PasteHelper.copy(entry.text) }
                            .buttonStyle(Design.GhostButtonStyle())
                        Button(L("Вставить")) { PasteHelper.paste(entry.text) }
                            .buttonStyle(Design.GhostButtonStyle())
                        Button(action: { store.delete(entry) }) {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(Design.GhostButtonStyle())
                    }
                    .padding(.vertical, 6)
                    if entry.id != recent.last?.id {
                        Rectangle().fill(Design.hairline).frame(height: 1)
                    }
                }
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 20).fill(Design.panel))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Design.hairline, lineWidth: 0.75))
        }
    }
}
