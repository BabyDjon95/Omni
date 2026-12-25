import SwiftUI
import AppKit

/// Карточка диагностики Screen Recording: объясняет проблему устаревшего
/// разрешения после пересборки (ad-hoc подпись) и даёт кнопки исправления.
struct ScreenRecordingPermissionCard: View {
    @ObservedObject private var l10n = L10n.shared
    var onChanged: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "lock")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Design.amber)
                Text(L("Нет доступа к записи экрана"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Design.textPrimary)
            }
            Text(L("Выдайте разрешение в Системные настройки → Конфиденциальность → Запись экрана. После пересборки приложения macOS привязывает разрешение к старой сборке — в настройках галочка стоит, но система его не принимает. Нажмите «Сбросить разрешение», выдайте заново и перезапустите Omni."))
                .font(.system(size: 11))
                .foregroundStyle(Design.textMuted)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button(L("Открыть настройки")) {
                    ScreenRecordingPermission.openSettings()
                }
                .buttonStyle(Design.SecondaryButtonStyle())
                Button(L("Сбросить разрешение")) {
                    ScreenRecordingPermission.reset()
                    _ = ScreenRecordingPermission.request()
                    onChanged()
                }
                .buttonStyle(Design.SecondaryButtonStyle())
                Button(L("Перезапустить Omni")) {
                    ScreenRecordingPermission.relaunch()
                }
                .buttonStyle(Design.PrimaryButtonStyle())
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Design.amber.opacity(0.10)))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Design.amber.opacity(0.24), lineWidth: 0.75))
    }
}
