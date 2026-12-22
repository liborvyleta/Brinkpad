import AudioToolbox
import CoreAudio
import Foundation

/// Turns every microphone off at the system level, so no app hears anything,
/// whichever microphone it picked. Needs no permission and never listens.
@MainActor
final class Microphone {
    static let shared = Microphone()
    /// Called with the new state, also when something else changed it.
    var onChange: ((Bool) -> Void)?

    /// The microphone in use is off.
    private(set) var isMuted = false

    /// Volumes to go back to, for microphones without a mute switch, by UID.
    /// On disk, so that a crash doesn't leave a microphone silent for good.
    private var volumes: [String: Float] {
        get { UserDefaults.standard.dictionary(forKey: "microphoneVolumes") as? [String: Float] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "microphoneVolumes") }
    }
    /// Microphones turned off by us. Those plugged in later are added.
    private var silenced: Set<AudioDeviceID> = []
    /// Changes arrive with a delay; until then a device may report its old state.
    private var settled = Date.distantPast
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

    /// - Returns: the new state, or nil when this microphone can't be turned off.
    @discardableResult
    func toggle() -> Bool? {
        guard let current = AudioDevice.defaultInput else { return nil }
        let wanted = !current.isSilent
        settled = Date().addingTimeInterval(1)
        if wanted {
            for device in AudioDevice.microphones(including: current) { silence(device) }
        } else {
            release()
        }
        // Report what the microphone says, not what we asked for.
        let deadline = Date().addingTimeInterval(0.3)
        while current.isSilent != wanted, Date() < deadline { usleep(5000) }
        if current.isSilent != wanted { silenced = [] }
        refresh()
        return isMuted == wanted ? wanted : nil
    }

    /// Gives the microphones back, so quitting never leaves one silent.
    func restore() {
        if !silenced.isEmpty { release() }
    }

    private func silence(_ device: AudioDevice) {
        if device.setMuted(true) {
            silenced.insert(device.id)
        } else if let volume = device.volume, let uid = device.uid {
            if volume > 0 { volumes[uid] = volume }
            device.setVolume(0)
            silenced.insert(device.id)
        }
    }

    private func release() {
        silenced = []
        settled = Date().addingTimeInterval(1)
        var saved = volumes
        let current = AudioDevice.defaultInput
        for device in AudioDevice.microphones(including: current) {
            device.setMuted(false)
            if let uid = device.uid, let volume = saved.removeValue(forKey: uid) {
                device.setVolume(volume)
            } else if device.id == current?.id, device.volume == 0 {
                // Turned all the way down in System Settings.
                device.setVolume(0.75)
            }
        }
        volumes = saved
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
        silenced.formIntersection(devices.map(\.id))

        if !silenced.isEmpty {
            // Someone chose to speak again, for example with the button in the meeting app.
            if Date() > settled, devices.contains(where: { silenced.contains($0.id) && $0.hasMute && !$0.isSilent }) {
                release()
            } else {
                // New microphones start off too, and automatic gain must not bring one back.
                for device in devices where !device.isSilent && !(silenced.contains(device.id) && device.hasMute) {
                    silence(device)
                }
            }
        }

        let muted = current?.isSilent ?? false
        if muted != isMuted {
            isMuted = muted
            onChange?(muted)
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
struct AudioDevice {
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

    var isSilent: Bool {
        number(.init(kAudioDevicePropertyMute)) == 1 || volume == 0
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

    func setVolume(_ volume: Float) {
        var address = AudioObjectPropertyAddress(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        var value = Float32(volume)
        AudioObjectSetPropertyData(id, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &value)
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
