import AppKit

struct ClipboardEntry: Identifiable, Codable, Equatable {
    var id: UUID
    var kind: Kind
    var textPreview: String
    var date: Date
    var pinned: Bool
    var data: Data? // PNG-данные для изображений; nil для текста
    /// Распознанный текст изображения (OCR). nil — ещё не распознавали.
    var ocrText: String?

    init(kind: Kind, textPreview: String, date: Date, pinned: Bool, data: Data?,
         ocrText: String? = nil) {
        self.id = UUID()
        self.kind = kind
        self.textPreview = textPreview
        self.date = date
        self.pinned = pinned
        self.data = data
        self.ocrText = ocrText
    }

    enum Kind: String, Codable {
        case text, image
    }

    /// Превью для показа: у изображений размеры локализуются под текущий язык,
    /// даже если запись была создана на другом языке.
    var displayPreview: String {
        guard kind == .image else { return textPreview }
        let dims = textPreview.split(separator: " ").last.map(String.init) ?? ""
        return dims.isEmpty ? textPreview : LF("Изображение %@", dims)
    }
}

@MainActor
final class ClipboardManager: ObservableObject {
    @Published var entries: [ClipboardEntry] = []
    @Published var isPaused = false

    let settings: AppSettings

    private var lastChangeCount = NSPasteboard.general.changeCount
    private let storageKey = "omni.clipboard.v1"
    private var timer: Timer?
    private var ocrTasks: Set<UUID> = []

    init(settings: AppSettings) {
        self.settings = settings
        load()
        lastChangeCount = NSPasteboard.general.changeCount
    }

    func startPolling() {
        stopPolling()
        timer = Timer.scheduledTimer(withTimeInterval: settings.clipboardPollInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
    }

    func stopPolling() {
        timer?.invalidate()
        timer = nil
    }

    func poll() {
        guard !isPaused else { return }
        let pasteboard = NSPasteboard.general
        guard pasteboard.changeCount != lastChangeCount else { return }
        lastChangeCount = pasteboard.changeCount

        if let image = pasteboard.readObjects(forClasses: [NSImage.self], options: [:])?.first as? NSImage,
           let tiff = image.tiffRepresentation,
           let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            let entry = ClipboardEntry(
                kind: .image,
                textPreview: LF("Изображение %d×%d", Int(image.size.width), Int(image.size.height)),
                date: Date(), pinned: false, data: png)
            add(entry)
        } else if let text = pasteboard.string(forType: .string), !text.isEmpty {
            let entry = ClipboardEntry(
                kind: .text,
                textPreview: text,
                date: Date(), pinned: false, data: nil)
            add(entry)
        }
    }

    func add(_ entry: ClipboardEntry) {
        // Дедуп: текст — по содержимому, изображение — по данным (размер
        // 200×200 у разных картинок одинаков, а содержимое разное).
        let duplicate = entries.contains { existing in
            guard existing.kind == entry.kind, !existing.pinned else { return false }
            if entry.kind == .image { return existing.data == entry.data }
            return existing.textPreview == entry.textPreview
        }
        guard !duplicate else { return }
        entries.insert(entry, at: 0)
        trim()
        save()
        if entry.kind == .image {
            scheduleOCR(for: entry.id)
        }
    }

    /// Асинхронно распознаёт текст картинки и кладёт его в запись, чтобы
    /// поиск по буферу находил фото по тексту на нём.
    private func scheduleOCR(for entryID: UUID) {
        guard !ocrTasks.contains(entryID) else { return }
        ocrTasks.insert(entryID)
        Task { @MainActor [weak self] in
            defer { self?.ocrTasks.remove(entryID) }
            guard let self,
                  let index = self.entries.firstIndex(where: { $0.id == entryID }),
                  self.entries[index].kind == .image,
                  self.entries[index].ocrText == nil,
                  let data = self.entries[index].data,
                  let image = NSImage(data: data) else { return }
            let text = await ScreenshotService.ocrText(in: image) ?? ""
            guard let idx = self.entries.firstIndex(where: { $0.id == entryID }) else { return }
            self.entries[idx].ocrText = text
            self.save()
        }
    }

    func restore(_ entry: ClipboardEntry) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        switch entry.kind {
        case .text:
            pasteboard.setString(entry.textPreview, forType: .string)
        case .image:
            if let data = entry.data, let image = NSImage(data: data) {
                pasteboard.writeObjects([image])
            }
        }
        // Это не новое копирование пользователя — не дублируем в истории.
        lastChangeCount = pasteboard.changeCount
    }

    func updateText(_ entry: ClipboardEntry, text: String) {
        guard let index = entries.firstIndex(where: { $0.id == entry.id }),
              entries[index].kind == .text,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return }
        entries[index].textPreview = text
        save()
    }

    func togglePin(_ entry: ClipboardEntry) {
        guard let index = entries.firstIndex(where: { $0.id == entry.id }) else { return }
        entries[index].pinned.toggle()
        save()
    }

    func delete(_ entry: ClipboardEntry) {
        entries.removeAll { $0.id == entry.id }
        save()
    }

    func clearUnpinned() {
        entries.removeAll { !$0.pinned }
        save()
    }

    private func trim() {
        let pinned = entries.filter { $0.pinned }
        let unpinned = entries.filter { !$0.pinned }
        let keep = Array(unpinned.prefix(max(0, settings.clipboardMaxEntries - pinned.count)))
        entries = pinned + keep
        entries.sort { $0.date > $1.date }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(entries) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    private func load() {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode([ClipboardEntry].self, from: data) {
            entries = decoded
            for entry in entries where entry.kind == .image && entry.ocrText == nil {
                scheduleOCR(for: entry.id)
            }
        }
    }
}
