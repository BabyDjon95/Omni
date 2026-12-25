import SwiftUI
import AppKit

struct ClipboardView: View {
    @ObservedObject var manager: ClipboardManager
    @ObservedObject private var l10n = L10n.shared
    var onBack: (() -> Void)? = nil
    @State private var query = ""
    @State private var filter: Filter = .all
    @State private var selectedID: UUID?
    @State private var editingID: UUID?
    @State private var draftText = ""

    private enum Filter: String, CaseIterable, Identifiable {
        case all, text, image
        var id: String { rawValue }
        var title: String {
            switch self {
            case .all: return L("Все")
            case .text: return L("Текст")
            case .image: return L("Фото")
            }
        }
    }

    private var filtered: [ClipboardEntry] {
        manager.entries.filter { entry in
            let matchesQuery = query.isEmpty
                || entry.textPreview.localizedCaseInsensitiveContains(query)
                || (entry.ocrText?.localizedCaseInsensitiveContains(query) ?? false)
            let matchesFilter: Bool
            switch filter {
            case .all: matchesFilter = true
            case .text: matchesFilter = entry.kind == .text
            case .image: matchesFilter = entry.kind == .image
            }
            return matchesQuery && matchesFilter
        }
    }

    private var selectedEntry: ClipboardEntry? {
        if let id = selectedID, let found = filtered.first(where: { $0.id == id }) {
            return found
        }
        return filtered.first
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                ZStack {
                    VStack(spacing: 6) {
                        Text(L("Буфер"))
                            .font(.system(size: 30, weight: .semibold))
                            .foregroundStyle(Design.textPrimary)
                        Text(L("История копий, поиск и закрепление."))
                            .font(.system(size: 13))
                            .foregroundStyle(Design.textMuted)
                    }
                    if let onBack {
                        HStack {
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
                            Spacer()
                        }
                    }
                }
                .frame(maxWidth: .infinity)

                HStack(spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Design.textFaint)
                        TextField(L("Поиск по истории и тексту фото"), text: $query)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13))
                            .foregroundStyle(Design.textPrimary)
                        if !query.isEmpty {
                            Button { query = "" } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(Design.textFaint)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 12)
                    .frame(width: 320, height: 40)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Design.panel))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Design.hairline, lineWidth: 0.75))

                    ForEach(Filter.allCases) { item in
                        filterButton(item)
                    }

                    Spacer(minLength: 8)

                    Toggle(L("Пауза"), isOn: $manager.isPaused)
                        .toggleStyle(.switch)
                        .tint(Design.soft)
                        .font(.system(size: 12))
                        .foregroundStyle(Design.textMuted)
                        .fixedSize()

                    Button { manager.clearUnpinned() } label: {
                        Text(L("Очистить")).lineLimit(1).fixedSize()
                    }
                    .buttonStyle(Design.SecondaryButtonStyle())
                }
                .frame(maxWidth: 920)

                if filtered.isEmpty {
                    emptyState
                } else {
                    HStack(alignment: .top, spacing: 16) {
                        listPanel
                            .frame(width: 360, height: 500)
                        previewPanel
                            .frame(maxWidth: .infinity, minHeight: 500, maxHeight: 500,
                                   alignment: .topLeading)
                    }
                    .frame(maxWidth: 920)
                }
            }
            .frame(maxWidth: 920)
            .padding(.horizontal, 32)
            .padding(.vertical, 28)
            .frame(maxWidth: .infinity)
        }
        .onChange(of: selectedEntry?.id) { _, _ in
            editingID = nil
            draftText = ""
        }
    }

    private var listPanel: some View {
        ScrollView {
            LazyVStack(spacing: 2) {
                ForEach(filtered) { entry in
                    entryRow(entry)
                }
            }
            .padding(8)
        }
        .frame(maxHeight: 500)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .background(RoundedRectangle(cornerRadius: 18).fill(Design.panel))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Design.hairline, lineWidth: 0.75))
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: query.isEmpty ? "clipboard" : "magnifyingglass")
                .font(.system(size: 28, weight: .medium))
                .foregroundStyle(Design.textFaint)
            Text(query.isEmpty ? L("Пока пусто") : L("Ничего не найдено"))
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Design.textPrimary)
            Text(query.isEmpty
                 ? L("Скопируйте что-нибудь — оно появится здесь автоматически.")
                 : L("Попробуйте другой запрос или фильтр."))
                .font(.system(size: 12))
                .foregroundStyle(Design.textMuted)
        }
        .frame(maxWidth: .infinity, minHeight: 320)
    }

    private func filterButton(_ item: Filter) -> some View {
        let active = filter == item
        return Button { filter = item } label: {
            Text(item.title)
                .font(.system(size: 12, weight: active ? .semibold : .medium))
                .foregroundStyle(active ? Design.textPrimary : Design.textMuted)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 9)
                        .fill(active ? Design.raised : Color.clear))
        }
        .buttonStyle(.plain)
    }

    private func entryRow(_ entry: ClipboardEntry) -> some View {
        let selected = selectedEntry?.id == entry.id
        return Button {
            selectedID = entry.id
            editingID = nil
            draftText = ""
        } label: {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 1)
                    .fill(Design.ice)
                    .frame(width: 2, height: 30)
                    .opacity(selected ? 1 : 0.62)
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.displayPreview.replacingOccurrences(of: "\n", with: " "))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Design.textPrimary)
                        .lineLimit(1)
                    if entry.kind == .image, let ocr = entry.ocrText, !ocr.isEmpty {
                        Text(ocr.replacingOccurrences(of: "\n", with: " "))
                            .font(.system(size: 11))
                            .foregroundStyle(Design.textMuted)
                            .lineLimit(1)
                    }
                    Text(LDate(entry.date, .dateTime.hour().minute()))
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(Design.textFaint)
                }
                Spacer(minLength: 6)
                if entry.pinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(Design.soft)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(selected ? Design.raised : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onTapGesture(count: 2) { manager.restore(entry) }
    }

    @ViewBuilder
    private var previewPanel: some View {
        if let entry = selectedEntry {
            let editing = editingID == entry.id
            VStack(alignment: .leading, spacing: 12) {
                Text(editing ? L("Редактирование") : L("Предпросмотр"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Design.textPrimary)

                if editing && entry.kind == .text {
                    TextEditor(text: $draftText)
                        .font(.system(size: 14))
                        .foregroundStyle(Design.textPrimary)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .frame(minHeight: 180, maxHeight: 280)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Design.raised))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(Design.hairline, lineWidth: 0.75))
                } else {
                    ScrollView {
                        if entry.kind == .image, let data = entry.data, let image = NSImage(data: data) {
                            VStack(alignment: .leading, spacing: 10) {
                                Image(nsImage: image)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(maxWidth: .infinity)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                if let ocr = entry.ocrText, !ocr.isEmpty {
                                    Text(L("Распознанный текст"))
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(Design.textMuted)
                                    Text(ocr)
                                        .font(.system(size: 12))
                                        .foregroundStyle(Design.textPrimary)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .textSelection(.enabled)
                                }
                            }
                        } else {
                            Text(entry.displayPreview)
                                .font(.system(size: 14))
                                .foregroundStyle(Design.textPrimary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                        }
                    }
                    .frame(maxHeight: 280, alignment: .topLeading)
                }

                Rectangle().fill(Design.hairline).frame(height: 1)
                Text(LF("Скопировано %@", LDate(entry.date, .dateTime.day().month().hour().minute())))
                    .font(.system(size: 11))
                    .foregroundStyle(Design.textFaint)

                Spacer(minLength: 0)

                if editing && entry.kind == .text {
                    HStack(spacing: 8) {
                        Button {
                            manager.updateText(entry, text: draftText)
                            editingID = nil
                            draftText = ""
                        } label: {
                            Text(L("Сохранить")).lineLimit(1).fixedSize()
                        }
                        .buttonStyle(Design.PrimaryButtonStyle())
                        .disabled(draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        Button {
                            editingID = nil
                            draftText = ""
                        } label: {
                            Text(L("Отмена")).lineLimit(1).fixedSize()
                        }
                        .buttonStyle(Design.SecondaryButtonStyle())

                        Spacer(minLength: 8)
                    }
                } else {
                    HStack(spacing: 8) {
                        Button { manager.restore(entry) } label: {
                            Text(L("Копировать")).lineLimit(1).fixedSize()
                        }
                        .buttonStyle(Design.PrimaryButtonStyle())
                        Button { paste(entry) } label: {
                            Text(L("Вставить")).lineLimit(1).fixedSize()
                        }
                        .buttonStyle(Design.SecondaryButtonStyle())
                        if entry.kind == .text {
                            Button {
                                editingID = entry.id
                                draftText = entry.textPreview
                            } label: {
                                Text(L("Редактировать")).lineLimit(1).fixedSize()
                            }
                            .buttonStyle(Design.SecondaryButtonStyle())
                        } else if entry.kind == .image {
                            Button { editImage(entry) } label: {
                                Text(L("Редактировать")).lineLimit(1).fixedSize()
                            }
                            .buttonStyle(Design.SecondaryButtonStyle())
                        }
                        Spacer(minLength: 8)
                        Button { manager.togglePin(entry) } label: {
                            Image(systemName: entry.pinned ? "pin.fill" : "pin")
                        }
                        .buttonStyle(Design.IconButtonStyle(size: 30, tint: entry.pinned ? Design.soft : Design.textMuted))
                        Button { manager.delete(entry) } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(Design.IconButtonStyle(size: 30))
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, minHeight: 500, maxHeight: 500,
                   alignment: .topLeading)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .background(RoundedRectangle(cornerRadius: 18).fill(Design.panel))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Design.hairline, lineWidth: 0.75))
        }
    }

    private func paste(_ entry: ClipboardEntry) {
        manager.restore(entry)
        PasteHelper.sendCommandV(delay: 0.18)
    }

    private func editImage(_ entry: ClipboardEntry) {
        guard entry.kind == .image,
              let data = entry.data,
              let image = NSImage(data: data) else { return }
        ScreenshotEditorWindowController.shared.show(image: image, settings: manager.settings)
    }
}
