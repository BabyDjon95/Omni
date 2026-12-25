import AppKit
import Carbon

/// Регистрация нескольких глобальных горячих клавиш через Carbon.
/// Без разрешения Accessibility. При смене привязок — unregister всех + register заново.
@MainActor
final class HotKeyManager {

    /// Unbuffered stderr — print() в SwiftPM-бинаре буферизуется при редиректе в файл.
    private static func log(_ message: String) {
        if let data = (message + "\n").data(using: .utf8) {
            FileHandle.standardError.write(data)
        }
    }
    static let shared = HotKeyManager()

    /// Пока открыт рекордер привязок, глобальные клавиши не срабатывают:
    /// иначе нажатие правого ⌘ (уже забинженного) запускало бы диктовку
    /// прямо во время записи новой комбинации.
    nonisolated(unsafe) static var isSuspended = false

    var onTrigger: ((HotKeyAction) -> Void)?

    private var hotKeyRefs: [HotKeyAction: EventHotKeyRef] = [:]
    private var appliedBindings: [HotKeyBinding] = []
    private var eventHandlerRef: EventHandlerRef?
    /// Мониторы flagsChanged для одиночных клавиш-модификаторов.
    private var modifierMonitors: [Any] = []
    private var modifierKeyActions: [UInt32: HotKeyAction] = [:]

    private init() {
        installHandler()
    }

    func apply(bindings: [HotKeyBinding]) {
        // apply() зовётся и в init, и в onReceive при первом старте — не
        // перерегистрируем, если применённый набор уже совпадает.
        guard bindings != appliedBindings else { return }
        for (_, ref) in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
        removeModifierMonitors()
        modifierKeyActions.removeAll()
        for binding in bindings {
            if binding.isModifierOnly {
                modifierKeyActions[binding.keyCode] = binding.action
            } else {
                register(binding)
            }
        }
        if !modifierKeyActions.isEmpty {
            installModifierMonitors()
        }
        appliedBindings = bindings
    }

    // MARK: - Одиночные клавиши-модификаторы

    /// Определяет момент нажатия клавиши-модификатора по flagsChanged.
    private final class ModifierPressTracker: @unchecked Sendable {
        private let lock = NSLock()
        private var lastFlagState: [UInt32: Bool] = [:]

        func isPress(code: UInt32, flagPresent: Bool) -> Bool {
            lock.lock()
            defer { lock.unlock() }
            let wasPresent = lastFlagState[code] ?? false
            lastFlagState[code] = flagPresent
            // Аппаратное состояние точнее (различает левый/правый модификатор);
            // синтетические события keyState не меняют — ловим по фронту флага.
            if CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(code)) {
                return true
            }
            return flagPresent && !wasPresent
        }
    }

    private static func modifierFlag(for code: UInt32) -> NSEvent.ModifierFlags {
        switch code {
        case 54, 55: return .command
        case 56, 60: return .shift
        case 58, 61: return .option
        case 59, 62: return .control
        case 63: return .function
        default: return []
        }
    }

    /// RegisterEventHotKey не умеет биндить сам модификатор (правый ⌘ и т.п.),
    /// поэтому такие привязки ловим через flagsChanged. Глобальный монитор
    /// требует разрешения Accessibility (Универсальный доступ).
    private func installModifierMonitors() {
        let map = modifierKeyActions
        let tracker = ModifierPressTracker()
        let handler: (NSEvent) -> Void = { event in
            guard !HotKeyManager.isSuspended else { return }
            let code = UInt32(event.keyCode)
            guard let action = map[code] else { return }
            let flag = Self.modifierFlag(for: code)
            let flagPresent = !flag.isEmpty && event.modifierFlags.contains(flag)
            guard tracker.isPress(code: code, flagPresent: flagPresent) else { return }
            DispatchQueue.main.async {
                HotKeyManager.shared.handle(id: action.ordinal)
            }
        }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged, handler: handler) {
            modifierMonitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged, handler: { event in
            handler(event)
            return event
        }) {
            modifierMonitors.append(local)
        }
        if !AXIsProcessTrusted() {
            Self.log("[Omni] Modifier-only hotkey requires Accessibility permission")
        }
    }

    private func removeModifierMonitors() {
        for monitor in modifierMonitors {
            NSEvent.removeMonitor(monitor)
        }
        modifierMonitors.removeAll()
    }

    private func installHandler() {
        var eventType = EventTypeSpec(eventClass: UInt32(kEventClassKeyboard),
                                      eventKind: UInt32(kEventHotKeyPressed))
        let handler: EventHandlerUPP = { _, eventRef, _ -> OSStatus in
            guard let eventRef else { return noErr }
            var id = EventHotKeyID()
            guard GetEventParameter(eventRef, EventParamName(kEventParamDirectObject),
                                    EventParamType(typeEventHotKeyID),
                                    nil, MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr else {
                return noErr
            }
            DispatchQueue.main.async {
                HotKeyManager.shared.handle(id: id.id)
            }
            return noErr
        }
        var handlerRef: EventHandlerRef?
        InstallEventHandler(GetEventDispatcherTarget(), handler, 1, &eventType, nil, &handlerRef)
        eventHandlerRef = handlerRef
    }

    private func handle(id: UInt32) {
        guard !Self.isSuspended else { return }
        guard let action = HotKeyAction.allCases.first(where: { UInt32($0.ordinal) == id }) else {
            Self.log("[Omni] Hotkey fired with unknown id \(id)")
            return
        }
        Self.log("[Omni] Hotkey triggered: \(action.rawValue)")
        onTrigger?(action)
    }

    private func register(_ binding: HotKeyBinding) {
        let hotKeyID = EventHotKeyID(signature: OSType("VOXC".fourCharCode),
                                     id: UInt32(binding.action.ordinal))
        var ref: EventHotKeyRef?
        // inTarget обязан быть GetEventDispatcherTarget(): с nil Carbon
        // возвращает paramErr (-50) и горячие клавиши не регистрируются.
        let status = RegisterEventHotKey(binding.keyCode, binding.modifiers, hotKeyID,
                                         GetEventDispatcherTarget(), 0, &ref)
        if status != noErr || ref == nil {
            Self.log("[Omni] RegisterEventHotKey FAILED: \(binding.display) status=\(status)")
            return
        }
        Self.log("[Omni] Hotkey registered: \(binding.display) -> \(binding.action.rawValue)")
        hotKeyRefs[binding.action] = ref!
    }
}

extension HotKeyAction {
    /// Стабильный id для EventHotKeyID (не hash — детерминирован).
    var ordinal: UInt32 {
        switch self {
        case .dictation: return 1
        case .screenshotRegionEditor: return 2
        case .clipboard: return 3
        case .palette: return 4
        case .screenshotRegionClipboard: return 5
        case .screenshotFullClipboard: return 6
        case .screenshotFullEditor: return 7
        }
    }
}

extension String {
    var fourCharCode: UInt32 {
        var value: UInt32 = 0
        for scalar in unicodeScalars.prefix(4) {
            value = (value << 8) | scalar.value
        }
        return value
    }
}
