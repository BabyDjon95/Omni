import SwiftUI
import AppKit
import Combine

struct ScreenshotTabView: View {
    @ObservedObject var service: ScreenshotService
    @ObservedObject var settings: AppSettings

    @ObservedObject private var index = ScreenshotIndexStore.shared
    @ObservedObject private var l10n = L10n.shared
    @State private var screenPermissionGranted = ScreenRecordingPermission.isGranted
    @State private var query = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 6) {
                    Text(L("Скриншот"))
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundStyle(Design.textPrimary)
                    Text(L("Захват, разметка и распознавание текста."))
                        .font(.system(size: 13))
                        .foregroundStyle(Design.textMuted)
                }
                .frame(maxWidth: .infinity)

                if !screenPermissionGranted {
                    ScreenRecordingPermissionCard(onChanged: { refreshPermission() })
                }
                if let error = service.errorMessage {
                    Design.banner(error, tint: Design.danger)
                }

                HStack(spacing: 16) {
                    captureCard(
                        title: L("Область"),
                        subtitle: L("Выделите область мышью"),
                        key: settings.binding(for: .screenshotRegionEditor)?.display ?? "⌥⇧3"
                    ) {
                        service.beginRegionCapture()
                    }
                    captureCard(
                        title: L("Весь экран"),
                        subtitle: L("Снимок текущего дисплея"),
                        key: L("Сделать снимок")
                    ) {
                        Task { await service.captureScreen() }
                    }
                }
                .frame(maxWidth: 920)

                searchPanel
                    .frame(maxWidth: 920)

                if let image = service.capturedImage {
                    recentPanel(image)
                        .frame(maxWidth: 920)
                } else {
                    hintPanel
                        .frame(maxWidth: 920)
                }
            }
            .frame(maxWidth: 920)
            .padding(.horizontal, 32)
            .padding(.vertical, 28)
            .frame(maxWidth: .infinity)
        }
        .onAppear { refreshPermission() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshPermission()
        }
        .task { index.scan(directory: settings.screenshotSaveDirectoryURL) }
        .onChange(of: settings.screenshotSaveDirectoryPath) { _, _ in
            index.scan(directory: settings.screenshotSaveDirectoryURL)
        }
    }

    // MARK: - OCR search

    private var results: [IndexedScreenshot] {
        index.search(query, limit: 8)
    }

    private var searchPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Design.textFaint)
                TextField(L("Поиск по тексту сохранённых скриншотов…"), text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .foregroundStyle(Design.textPrimary)
                if index.isIndexing {
                    Text(L("Индексирую…"))
                        .font(.system(size: 11))
                        .foregroundStyle(Design.textMuted)
                } else if !query.isEmpty {
                    Text("\(results.count)")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(Design.textFaint)
                }
                if !query.isEmpty {
                    Button { query = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(Design.textFaint)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 40)
            .background(RoundedRectangle(cornerRadius: 12).fill(Design.raised))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Design.hairline, lineWidth: 0.75))

            if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(index.entries.isEmpty
                     ? L("Поиск работает по распознанному тексту: сохраните скриншот из редактора, и он появится в индексе.")
                     : LF("В индексе %d скриншотов · поиск по распознанному тексту и имени файла", index.entries.count))
                    .font(.system(size: 12))
                    .foregroundStyle(Design.textMuted)
            } else if results.isEmpty {
                Text(L("Ничего не найдено"))
                    .font(.system(size: 12))
                    .foregroundStyle(Design.textMuted)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(results.enumerated()), id: \.element.id) { offset, entry in
                        if offset > 0 {
                            Rectangle().fill(Design.hairline).frame(height: 1)
                        }
                        searchRow(entry)
                    }
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20).fill(Design.panel))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Design.hairline, lineWidth: 0.75))
    }

    private func searchRow(_ entry: IndexedScreenshot) -> some View {
        HStack(spacing: 14) {
            Group {
                if let image = NSImage(contentsOf: entry.url) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: "photo")
                        .font(.system(size: 18))
                        .foregroundStyle(Design.textFaint)
                }
            }
            .frame(width: 72, height: 48)
            .background(Design.raised)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Design.hairline, lineWidth: 0.75))

            VStack(alignment: .leading, spacing: 3) {
                Text(entry.fileName)
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(Design.textPrimary)
                    .lineLimit(1)
                Text(snippet(for: entry))
                    .font(.system(size: 12))
                    .foregroundStyle(Design.textMuted)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                Button(L("Открыть")) { openInEditor(entry) }
                    .buttonStyle(Design.SecondaryButtonStyle())
                Button { NSWorkspace.shared.activateFileViewerSelecting([entry.url]) } label: {
                    Image(systemName: "folder")
                }
                .buttonStyle(Design.IconButtonStyle(size: 28))
                .help(L("Показать в Finder"))
            }
        }
        .padding(.vertical, 10)
    }

    private func snippet(for entry: IndexedScreenshot) -> String {
        let text = entry.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return L("Текст не распознан") }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty,
              let range = text.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) else {
            return String(text.prefix(120))
        }
        let start = text.index(range.lowerBound, offsetBy: -40, limitedBy: text.startIndex) ?? text.startIndex
        let end = text.index(range.upperBound, offsetBy: 80, limitedBy: text.endIndex) ?? text.endIndex
        let lead = start > text.startIndex ? "…" : ""
        let trail = end < text.endIndex ? "…" : ""
        return lead + text[start..<end].replacingOccurrences(of: "\n", with: " ") + trail
    }

    private func openInEditor(_ entry: IndexedScreenshot) {
        guard let image = NSImage(contentsOf: entry.url) else { return }
        ScreenshotEditorWindowController.shared.show(image: image, settings: settings)
    }

    private func captureCard(title: String, subtitle: String, key: String,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Design.textPrimary)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(Design.textMuted)
                Spacer(minLength: 0)
                Text(key)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(Design.textFaint)
            }
            .padding(22)
            .frame(maxWidth: .infinity, minHeight: 170, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20).fill(Design.panel))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Design.hairline, lineWidth: 0.75))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func recentPanel(_ image: NSImage) -> some View {
        HStack(alignment: .top, spacing: 20) {
            Image(nsImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 280, height: 150)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Design.hairline, lineWidth: 0.75))
            VStack(alignment: .leading, spacing: 6) {
                Text(L("Последний скриншот"))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Design.textPrimary)
                Text(String(format: "%@ · %d×%d", capturedDate, Int(image.size.width), Int(image.size.height)))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Design.textFaint)
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    Button(L("Открыть")) {
                        ScreenshotEditorWindowController.shared.show(service: service, settings: settings)
                    }
                    .buttonStyle(Design.PrimaryButtonStyle())
                    Button(L("Копировать")) {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.writeObjects([image])
                    }
                    .buttonStyle(Design.SecondaryButtonStyle())
                }
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: 190, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 20).fill(Design.panel))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Design.hairline, lineWidth: 0.75))
    }

    private var hintPanel: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(L("Сделайте первый скриншот"))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Design.textPrimary)
                Text(L("После захвата откроется отдельное окно редактора с инструментами разметки."))
                    .font(.system(size: 12))
                    .foregroundStyle(Design.textMuted)
            }
            Spacer()
        }
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 20).fill(Design.panel))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Design.hairline, lineWidth: 0.75))
    }

    private var capturedDate: String {
        let date = service.capturedAt ?? Date()
        return LDate(date, .dateTime.hour().minute())
    }

    private func refreshPermission() {
        screenPermissionGranted = ScreenRecordingPermission.isGranted
    }
}
