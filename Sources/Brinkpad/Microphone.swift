import AudioToolbox
import BrinkpadCore
import CoreAudio
import Foundation

/// Controls the system's audio inputs without recording from them.
@MainActor
final class Microphone {
    static let shared = Microphone()
    var onChange: (() -> Void)?
    private(set) var state = MicrophoneState.unavailable

    private var session = MicrophoneMute(
        mutedSwitches: Set(UserDefaults.standard.stringArray(forKey: "microphoneSwitches") ?? []),
        previousVolumes: UserDefaults.standard.dictionary(forKey: "microphoneVolumes") as? [String: Float] ?? [:]
    ) {
        didSet {
            if session.mutedSwitches != oldValue.mutedSwitches {
                UserDefaults.standard.set(Array(session.mutedSwitches), forKey: "microphoneSwitches")
            }
            if session.previousVolumes != oldValue.previousVolumes {
                UserDefaults.standard.set(session.previousVolumes, forKey: "microphoneVolumes")
            }
        }
    }
    private var observed: Set<AudioDeviceID> = []
    private var isObservingSystem = false

    /// Follows changes made elsewhere: a new headset, a meeting app, AirPods.
    func startObserving() {
        guard !isObservingSystem else { return }
        isObservingSystem = true
        for selector in [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultInputDevice] {
            observe(AudioObjectID(kAudioObjectSystemObject), .init(selector, kAudioObjectPropertyScopeGlobal))
        }
        refresh()
    }

    @discardableResult
    func toggle() -> MicrophoneState {
        let current = AudioDevice.defaultInput
        let devices = AudioDevice.microphones(including: current)
        guard let mute = session.toggle(devices, defaultInput: current) else {
            refresh()
            return .unavailable
        }
        // Core Audio can acknowledge a write before the device reports its new state.
        let deadline = Date().addingTimeInterval(0.3)
        while (MicrophoneState(devices) == .muted) != mute, Date() < deadline { usleep(5000) }
        refresh()
        if (mute && state == .live) || (!mute && state == .muted) { return .unavailable }
        return state
    }

    func restore() {
        session.restore(AudioDevice.microphones(including: AudioDevice.defaultInput))
    }

    private func refresh() {
        let current = AudioDevice.defaultInput
        let devices = AudioDevice.microphones(including: current)
        if isObservingSystem {
            for device in devices where observed.insert(device.id).inserted {
                observe(device.id, .init(kAudioDevicePropertyMute))
                observe(device.id, .init(kAudioHardwareServiceDeviceProperty_VirtualMainVolume))
            }
            observed.formIntersection(devices.map(\.id))
        }
        session.update(devices)
        let observedState = MicrophoneState(devices)
        if observedState != state {
            state = observedState
            onChange?()
        }
    }

    private func observe(_ object: AudioObjectID, _ address: AudioObjectPropertyAddress) {
        var address = address
        guard AudioObjectHasProperty(object, &address) else { return }
        AudioObjectAddPropertyListenerBlock(object, &address, .main) { _, _ in
            MainActor.assumeIsolated { Microphone.shared.refresh() }
        }
    }
}

private extension AudioObjectPropertyAddress {
    init(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeInput) {
        self.init(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
}

/// One audio input and the two ways to make it silent.
struct AudioDevice: MicrophoneInput {
    let id: AudioDeviceID

    static var defaultInput: AudioDevice? {
        let system = AudioDevice(id: AudioObjectID(kAudioObjectSystemObject))
        let id = system.number(.init(kAudioHardwarePropertyDefaultInputDevice, kAudioObjectPropertyScopeGlobal))
        return id.flatMap { $0 == kAudioObjectUnknown ? nil : AudioDevice(id: $0) }
    }

    /// Real microphones. Virtual ones belong to other apps and only pass sound on,
    /// so they are left alone unless one of them is the microphone in use.
    static func microphones(including current: AudioDevice?) -> [AudioDevice] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var address = AudioObjectPropertyAddress(kAudioHardwarePropertyDevices, kAudioObjectPropertyScopeGlobal)
        var size = UInt32(0)
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        if let current, !ids.contains(current.id) { ids.append(current.id) }
        return ids.map(AudioDevice.init).filter { $0.id == current?.id || ($0.hasInput && !$0.isVirtual) }
    }

    private var hasInput: Bool {
        var address = AudioObjectPropertyAddress(kAudioDevicePropertyStreams)
        var size = UInt32(0)
        return AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr && size > 0
    }

    private var isVirtual: Bool {
        let type = number(.init(kAudioDevicePropertyTransportType, kAudioObjectPropertyScopeGlobal))
        return type == kAudioDeviceTransportTypeVirtual || type == kAudioDeviceTransportTypeAggregate
            || type == kAudioDeviceTransportTypeAutoAggregate
    }

    var uid: String? {
        var address = AudioObjectPropertyAddress(kAudioDevicePropertyDeviceUID, kAudioObjectPropertyScopeGlobal)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }

    /// Some app is recording from it.
    var isInUse: Bool {
        number(.init(kAudioDevicePropertyDeviceIsRunningSomewhere, kAudioObjectPropertyScopeGlobal)) == 1
    }

    var muteSwitch: Bool? {
        number(.init(kAudioDevicePropertyMute)).map { $0 != 0 }
    }

    // MARK: Mute switch

    var hasMute: Bool { isSettable(.init(kAudioDevicePropertyMute)) }

    @discardableResult
    func setMuted(_ muted: Bool) -> Bool {
        guard hasMute else { return false }
        var address = AudioObjectPropertyAddress(kAudioDevicePropertyMute)
        var value = UInt32(muted ? 1 : 0)
        return AudioObjectSetPropertyData(id, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value) == noErr
    }

    // MARK: Input volume

    /// nil when it can't be changed.
    var volume: Float? {
        var address = AudioObjectPropertyAddress(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        guard isSettable(address) else { return nil }
        var value = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    func setVolume(_ volume: Float) -> Bool {
        var address = AudioObjectPropertyAddress(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        var value = Float32(volume)
        return AudioObjectSetPropertyData(id, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &value) == noErr
    }

    // MARK: Helpers

    private func number(_ address: AudioObjectPropertyAddress) -> UInt32? {
        var address = address
        guard AudioObjectHasProperty(id, &address) else { return nil }
        var value = UInt32(0)
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private func isSettable(_ address: AudioObjectPropertyAddress) -> Bool {
        var address = address
        var settable = DarwinBoolean(false)
        return AudioObjectHasProperty(id, &address)
            && AudioObjectIsPropertySettable(id, &address, &settable) == noErr && settable.boolValue
    }
}
