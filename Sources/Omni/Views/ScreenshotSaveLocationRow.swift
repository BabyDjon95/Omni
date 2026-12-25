import SwiftUI
import AppKit

/// Выбор папки для сохранения скриншотов. Используется в настройках
/// и в мастере первичной настройки.
struct ScreenshotSaveLocationRow: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L("Куда сохранять скриншоты"))
                    .font(.system(size: 13))
                    .foregroundStyle(Design.textPrimary)
                Text(settings.screenshotSaveDirectoryDisplay)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Design.textFaint)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 12)
            Button(L("Выбрать…")) { chooseFolder() }
                .buttonStyle(Design.SecondaryButtonStyle())
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.title = L("Куда сохранять скриншоты")
        panel.message = L("Выберите папку для сохранения скриншотов")
        panel.prompt = L("Выбрать")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        let current = settings.screenshotSaveDirectoryURL
        if FileManager.default.fileExists(atPath: current.path) {
            panel.directoryURL = current
        }
        if panel.runModal() == .OK, let url = panel.url {
            settings.screenshotSaveDirectoryPath = url.path
        }
    }
}
