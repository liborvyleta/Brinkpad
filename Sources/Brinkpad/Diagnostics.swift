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
        print("Microphone:      \(AudioDevice.defaultInput.map { !$0.hasMute && $0.volume == nil ? "can't be muted" : $0.isSilent ? "off" : "on" } ?? "none")")
        print("Accessibility:   \(ItemRunner.canPressKeys ? "allowed" : "not allowed (only needed for keyboard shortcuts)")")
    }

    private static func report(_ name: String, _ control: LevelControl) {
        print(name, control.read().map { "\(Int(($0 * 100).rounded())) %" } ?? "not available")
    }
}
