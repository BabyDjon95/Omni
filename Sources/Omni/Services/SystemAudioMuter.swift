import CoreAudio
import Foundation

/// Глушит системный вывод звука на время диктовки: музыка/видео не ставятся
/// на паузу, а устройство вывода переводится в mute, чтобы слышно было только
/// микрофон. На остановке возвращает прежнее состояние (если мы его меняли).
@MainActor
final class SystemAudioMuter {
    static let shared = SystemAudioMuter()

    private struct SavedState {
        let device: AudioDeviceID
        let viaVolume: Bool
        let volume: Float
    }

    private var saved: SavedState?
    private var isActive = false

    private init() {}

    func mute() {
        guard !isActive else { return }
        guard let device = Self.defaultOutputDevice() else { return }

        // Уже заглушено пользователем — ничего не меняем и потом не разглушаем.
        if let muted = Self.isMuted(device), muted { return }

        if Self.setMuted(device, true) {
            saved = SavedState(device: device, viaVolume: false, volume: 0)
            isActive = true
            return
        }
        // Fallback: устройство без mute — сохраняем громкость и ставим 0.
        if let volume = Self.volume(device), Self.setVolume(device, 0) {
            saved = SavedState(device: device, viaVolume: true, volume: volume)
            isActive = true
        }
    }

    func unmute() {
        guard isActive, let state = saved else { return }
        isActive = false
        saved = nil
        if state.viaVolume {
            _ = Self.setVolume(state.device, state.volume)
        } else {
            _ = Self.setMuted(state.device, false)
        }
    }

    // MARK: - CoreAudio

    private static func defaultOutputDevice() -> AudioDeviceID? {
        var device = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
        guard status == noErr, device != kAudioObjectUnknown else { return nil }
        return device
    }

    private static func isMuted(_ device: AudioDeviceID) -> Bool? {
        var muted: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectHasProperty(device, &address) else { return nil }
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &muted) == noErr else {
            return nil
        }
        return muted != 0
    }

    private static func setMuted(_ device: AudioDeviceID, _ muted: Bool) -> Bool {
        var value: UInt32 = muted ? 1 : 0
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectHasProperty(device, &address) else { return false }
        return AudioObjectSetPropertyData(
            device, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value) == noErr
    }

    private static func volume(_ device: AudioDeviceID) -> Float? {
        var value: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectHasProperty(device, &address) else { return nil }
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr else {
            return nil
        }
        return value
    }

    private static func setVolume(_ device: AudioDeviceID, _ volume: Float) -> Bool {
        var value: Float32 = volume
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectHasProperty(device, &address) else { return false }
        return AudioObjectSetPropertyData(
            device, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &value) == noErr
    }
}
