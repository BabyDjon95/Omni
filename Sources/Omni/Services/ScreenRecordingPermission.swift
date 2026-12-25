import AppKit
import CoreGraphics

/// Проверка, запрос, сброс и перезапуск для разрешения Screen Recording.
///
/// Нюанс ad-hoc подписи: после каждой пересборки меняется cdhash, и TCC
/// перестаёт сопоставлять старую галочку с новым бинарником. В настройках
/// разрешение выглядит включённым, но система возвращает denied
/// (`Failed to match existing code requirement` в логе tccd).
/// Сброс TCC + повторная выдача решают проблему.
@MainActor
enum ScreenRecordingPermission {
    static var deniedMessage: String {
        L("Нет доступа к записи экрана. Разрешите Omni в Системных настройках → Конфиденциальность → Запись экрана и перезапустите приложение. Если галочка уже стоит — нажмите «Сбросить разрешение»: после пересборки macOS привязал разрешение к старой сборке.")
    }

    static var isGranted: Bool {
        CGPreflightScreenCaptureAccess()
    }

    /// Показать системный запрос (добавляет приложение в Настройки).
    @discardableResult
    static func request() -> Bool {
        CGRequestScreenCaptureAccess()
    }

    /// Удалить TCC-запись для нашего bundle id.
    static func reset() {
        let bundleID = Bundle.main.bundleIdentifier ?? "com.omni.app"
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        task.arguments = ["reset", "ScreenCapture", bundleID]
        try? task.run()
        task.waitUntilExit()
    }

    /// Открыть Системные настройки → Конфиденциальность → Запись экрана.
    static func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    /// macOS применяет выданное Screen Recording только к новому процессу.
    static func relaunch() {
        let bundlePath = Bundle.main.bundlePath
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "sleep 0.6; /usr/bin/open \"\(bundlePath)\""]
        try? task.run()
        NSApp.terminate(nil)
    }
}
