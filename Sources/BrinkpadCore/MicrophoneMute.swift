/// The input controls that Core Audio exposes. A missing property gives no assurance of silence.
public protocol MicrophoneInput {
    var uid: String? { get }
    var muteSwitch: Bool? { get }
    var volume: Float? { get }
    func setMuted(_ muted: Bool) -> Bool
    func setVolume(_ volume: Float) -> Bool
}

public extension MicrophoneInput {
    var isSilent: Bool { muteSwitch == true || volume == 0 }
}

public enum MicrophoneState: Equatable {
    case live, mixed, muted, unavailable

    public init(_ inputs: [some MicrophoneInput]) {
        guard !inputs.isEmpty else { self = .unavailable; return }
        let silent = inputs.filter(\.isSilent).count
        switch silent {
        case 0: self = .live
        case inputs.count: self = .muted
        default: self = .mixed
        }
    }
}

/// Records only controls we changed. UIDs survive unplugging and reconnecting a microphone.
public struct MicrophoneMute {
    public private(set) var mutedSwitches: Set<String>
    public private(set) var previousVolumes: [String: Float]

    private enum Mode { case idle, muting, restoring }
    private var mode = Mode.idle
    /// A switch can read as off for a while after accepting a mute request.
    private var switchReadback: [String: Bool] = [:]

    public init(mutedSwitches: Set<String> = [], previousVolumes: [String: Float] = [:]) {
        self.mutedSwitches = mutedSwitches
        self.previousVolumes = previousVolumes
    }

    /// Returns the requested direction. The caller reads the resulting state from the devices.
    public mutating func toggle<Input: MicrophoneInput>(_ inputs: [Input], defaultInput: Input?) -> Bool? {
        guard !inputs.isEmpty else { return nil }
        let hasSavedChange = inputs.contains { input in
            guard let uid = input.uid else { return false }
            return (mutedSwitches.contains(uid) && input.muteSwitch == true)
                || (previousVolumes[uid] != nil && input.volume == 0)
        }
        if mode == .muting || hasSavedChange {
            mode = .restoring
            restore(inputs)
            return false
        }
        if MicrophoneState(inputs) == .muted {
            // An explicit unmute outside our own session operates on the selected system input.
            guard let defaultInput else { return nil }
            if defaultInput.muteSwitch == true { _ = defaultInput.setMuted(false) }
            if defaultInput.volume == 0 { _ = defaultInput.setVolume(0.75) }
            return false
        }
        mode = .muting
        update(inputs)
        return true
    }

    public mutating func update(_ inputs: [some MicrophoneInput]) {
        if mode == .restoring { return restore(inputs) }
        guard mode == .muting else { return }
        // A meeting app or the user reopened a switch we previously observed as muted.
        let reopened = inputs.contains { input in
            guard let uid = input.uid else { return false }
            return switchReadback[uid] == true && input.muteSwitch == false && !input.isSilent
        }
        if reopened { return restore(inputs) }

        var readback: [String: Bool] = [:]
        for input in inputs {
            guard let uid = input.uid else { continue }
            if !input.isSilent {
                if previousVolumes[uid] != nil {
                    // Automatic gain adjustments must not replace the original level.
                    _ = input.setVolume(0)
                } else if switchReadback[uid] == nil {
                    if input.muteSwitch == false, input.setMuted(true) {
                        mutedSwitches.insert(uid)
                    } else if let volume = input.volume, volume > 0, input.setVolume(0) {
                        previousVolumes[uid] = volume
                    }
                }
            }
            if mutedSwitches.contains(uid) { readback[uid] = input.muteSwitch == true }
        }
        switchReadback = readback
        if mutedSwitches.isEmpty && previousVolumes.isEmpty { mode = .idle }
    }

    /// Also used on quit. Opening and quitting the app alone never changes an input.
    public mutating func restore(_ inputs: [some MicrophoneInput]) {
        guard mode != .idle else { return }
        switchReadback.removeAll()
        for input in inputs {
            guard let uid = input.uid else { continue }
            if mutedSwitches.contains(uid), input.setMuted(false) || input.muteSwitch == false {
                mutedSwitches.remove(uid)
            }
            if let saved = previousVolumes[uid], let current = input.volume {
                // Keep a new level selected elsewhere while the device was disconnected.
                if (current > 0 && current != saved) || input.setVolume(saved) {
                    previousVolumes.removeValue(forKey: uid)
                }
            }
        }
        // A disconnected device can be restored when it comes back.
        mode = mutedSwitches.isEmpty && previousVolumes.isEmpty ? .idle : .restoring
    }
}
