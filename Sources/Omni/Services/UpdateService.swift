import AppKit
import Sparkle

/// Автообновления через Sparkle. Активируются, только когда в Info.plist
/// заданы SUFeedURL и SUPublicEDKey (их подставляет release-сборка).
/// В локальной dev-сборке кнопка честно сообщает, что канал не настроен.
@MainActor
final class UpdateService: ObservableObject {
    private var controller: SPUStandardUpdaterController?

    init() {
        let feed = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String ?? ""
        let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String ?? ""
        if !feed.isEmpty, !key.isEmpty {
            controller = SPUStandardUpdaterController(
                startingUpdater: true,
                updaterDelegate: nil,
                userDriverDelegate: nil)
        }
    }

    var isConfigured: Bool { controller != nil }

    func checkForUpdates() {
        if let controller {
            controller.checkForUpdates(nil)
            return
        }
        let alert = NSAlert()
        alert.messageText = L("Канал обновлений не настроен")
        alert.informativeText = L("Для автообновлений нужна release-сборка с SUFeedURL и SUPublicEDKey в Info.plist. Локальная сборка обновляется вручную через build.sh.")
        alert.alertStyle = .informational
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
}
