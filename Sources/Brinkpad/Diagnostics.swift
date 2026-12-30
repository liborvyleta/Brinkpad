import AppKit
import BrinkpadCore

/// `Brinkpad --diagnose` prints what works on this Mac. Reads only, changes nothing.
@MainActor
enum Diagnostics {
    static func run() {
        let system = ProcessInfo.processInfo.operatingSystemVersionString
        print("Brinkpad \(AppInfo.version), macOS \(system)")
        let source = TouchSource { _, _, _, _ in }
        source.start()
        print("Trackpads:       \(source.deviceCount)")
        report("Volume:         ", VolumeControl())
        report("Brightness:     ", BrightnessControl())
        report("Keyboard light: ", KeyboardLightControl())
        let inputs = AudioDevice.microphones(including: AudioDevice.defaultInput)
        let microphone: String
        switch MicrophoneState(inputs) {
        case .muted: microphone = "off"
        case .mixed: microphone = "some microphones are on"
        case .live: microphone = inputs.allSatisfy { !$0.hasMute && $0.volume == nil } ? "can't be muted" : "on"
        case .unavailable: microphone = "none"
        }
        print("Microphone:      \(microphone)")
        print("Accessibility:   \(ItemRunner.canPressKeys ? "allowed" : "not allowed (only needed to press keys)")")
    }

    private static func report(_ name: String, _ control: LevelControl) {
        print(name, control.read().map { "\(Int(($0 * 100).rounded())) %" } ?? "not available")
    }
}
