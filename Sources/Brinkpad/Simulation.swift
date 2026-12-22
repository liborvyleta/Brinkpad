#if DEBUG
import AppKit
import BrinkpadCore

/// Feeds synthetic fingers through the whole app: recognizer, controls and overlay.
/// Changes volume, brightness and keyboard light for a moment, then restores them.
@MainActor
enum Simulation {
    private static let pad = PadSize(width: 119, height: 80)

    static func run() -> Bool {
        NSApplication.shared.setActivationPolicy(.accessory)
        let gestures = GestureController()
        var preferences = Preferences()
        preferences.ignoreWhileTyping = false
        preferences.strip = PreferencesStore.defaultStrip()
        preferences.corners = [.topLeft: StripItem(kind: .system(.microphone))]
        preferences.cornerPress = false
        gestures.apply(preferences)

        var passed = true
        func check(_ name: String, _ ok: Bool, _ detail: String) {
            print(ok ? "ok  " : "FAIL", name, detail)
            passed = passed && ok
        }

        let cases: [(String, LevelControl, (Double) -> (Double, Double))] = [
            ("volume", VolumeControl(), { (117, $0) }),
            ("brightness", BrightnessControl(), { (2, $0) }),
            ("keyboard light", KeyboardLightControl(), { ($0, 78) }),
        ]
        for (name, control, point) in cases {
            guard let before = control.read() else {
                print("skip", name, "not available")
                continue
            }
            let up = before < 0.5
            let pointer = CGEvent(source: nil)?.location ?? .zero
            // After every frame, compare the level with the finger. Rounding to
            // whole segments accounts for up to 1/32 of the range.
            var largestGap = 0.0
            slide(gestures, from: point(up ? 25 : 55), to: point(up ? 55 : 25)) { travelled in
                let expected = before + (up ? 1 : -1) * travelled / LevelTracker.fullTravel
                if let level = control.read(), travelled > 0 { largestGap = max(largestGap, abs(level - expected)) }
            }
            let after = control.read() ?? before
            control.write(before)
            wait(0.4)
            let restored = control.read() ?? -1
            check(name, up ? after > before + 0.2 : after < before - 0.2,
                  String(format: "%.2f -> %.2f, restored %.2f", before, after, restored))
            check("  in step with the finger", largestGap < 0.045, String(format: "largest gap %.3f", largestGap))
            let moved = CGEvent(source: nil)?.location ?? .zero
            print("     pointer moved by", hypot(moved.x - pointer.x, moved.y - pointer.y))
        }

        // Opens the strip, then pulls away from the edge so that nothing runs.
        let front = NSWorkspace.shared.frontmostApplication
        slide(gestures, from: (20, 2), to: (90, 2), lift: false)
        let visible = NSApp.windows.contains { $0.isVisible && $0.alphaValue > 0 }
        slide(gestures, from: (90, 2), to: (90, 40))
        wait(0.5)
        check("strip appears", visible, "")
        check("strip cancels", NSWorkspace.shared.frontmostApplication == front, "")
        check("overlay hides", !NSApp.windows.contains { $0.isVisible }, "")
        cornerTap(gestures, check)
        // Every key has to exist in the current keyboard layout.
        let combos = ["⇧⌘O", "⇧⌘V", "⌘E", "⇧⌘K", "⌥Y", "⌃⌘H", "⇧⌘E", "⇧⌘S", "⇧⌘H", "⌘W", "⇧⌘P"].map { ($0, KeyCombo($0)) }
        let wrong = combos.filter { label, combo in
            combo.map { NSEvent.ModifierFlags(rawValue: $0.modifiers).symbols + label.suffix(1) != label } ?? true
        }
        check("meeting keys", wrong.isEmpty, wrong.map(\.0).joined(separator: " "))
        return passed
    }

    /// Presses a corner while a thumb rests, with a button that is only pretended.
    private static func press(_ gestures: GestureController, _ check: (String, Bool, String) -> Void) {
        var preferences = Preferences()
        preferences.ignoreWhileTyping = false
        preferences.corners = [.topRight: StripItem(kind: .system(.keepAwake))]
        gestures.apply(preferences)
        var isDown = false
        gestures.isButtonDown = { isDown }
        let wasAwake = KeepAwake.shared.isOn
        for i in 0..<30 {
            isDown = i >= 20
            let finger = Touch(id: 2, x: 112 - Double(i) * 0.1, y: 73, diameter: 10 + Double(i) * 0.5)
            let thumb = Touch(id: 1, x: 60, y: 8, diameter: 14)
            gestures.handle(
                device: 1, touches: i < 5 ? [thumb] : [thumb, finger], pad: pad, time: ProcessInfo.processInfo.systemUptime)
            wait(0.008)
        }
        let didRun = KeepAwake.shared.isOn != wasAwake
        let isCaught = NSApp.window(withWindowNumber: NSWindow.windowNumber(at: NSEvent.mouseLocation, belowWindowWithWindowNumber: 0)) != nil
        isDown = false
        gestures.handle(device: 1, touches: [], pad: pad, time: ProcessInfo.processInfo.systemUptime)
        wait(0.6)
        check("corner press with a resting thumb", didRun, "")
        check("  click is caught", isCaught, "")
        if KeepAwake.shared.isOn != wasAwake { KeepAwake.shared.toggle() }
        gestures.isButtonDown = { false }
        preferences.corners = [.topLeft: StripItem(kind: .system(.microphone))]
        preferences.cornerPress = false
        gestures.apply(preferences)
    }

    /// Turns the microphone off and on again, unless an app is using it.
    private static func cornerTap(_ gestures: GestureController, _ check: (String, Bool, String) -> Void) {
        press(gestures, check)
        guard let microphone = AudioDevice.defaultInput, !microphone.isInUse, !microphone.isSilent else {
            print("skip corner tap, the microphone is in use, off or missing")
            return
        }
        let volume = microphone.volume
        func tap(whileDown: () -> Void = {}) {
            for _ in 0..<12 {
                let touch = Touch(id: 1, x: 6, y: 74)
                gestures.handle(device: 1, touches: [touch], pad: pad, time: ProcessInfo.processInfo.systemUptime)
                wait(0.008)
            }
            whileDown()
            gestures.handle(device: 1, touches: [], pad: pad, time: ProcessInfo.processInfo.systemUptime)
            wait(0.1)
        }
        /// The window that a click at the pointer would go to now.
        func clickTarget() -> NSWindow? {
            NSApp.window(withWindowNumber: NSWindow.windowNumber(at: NSEvent.mouseLocation, belowWindowWithWindowNumber: 0))
        }
        var caught = false
        tap { caught = clickTarget() != nil }
        check("corner tap turns the microphone off", microphone.isSilent, "")
        check("  click is caught during the tap", caught, "")
        check("  and just after it", clickTarget() != nil, "")
        wait(0.6)
        check("  then clicks work again", clickTarget() == nil, clickTarget().map { "\($0.frame) passes clicks through: \($0.ignoresMouseEvents)" } ?? "")
        wait(0.6)
        check("  it stays off", microphone.isSilent, "")
        tap()
        check("another tap turns it on", !microphone.isSilent && microphone.volume == volume, "")
        Microphone.shared.toggle()
        let wasOff = microphone.isSilent
        Microphone.shared.restore()
        wait(0.2)
        check("quitting turns it on", wasOff && !microphone.isSilent && microphone.volume == volume, "")
        wait(1.7)
    }

    private static func slide(
        _ gestures: GestureController, from: (Double, Double), to: (Double, Double), lift: Bool = true,
        afterFrame: (Double) -> Void = { _ in }
    ) {
        var start: Double?
        for i in 0...40 {
            let t = Double(i) / 40
            let touch = Touch(id: 1, x: from.0 + (to.0 - from.0) * t, y: from.1 + (to.1 - from.1) * t)
            gestures.handle(device: 1, touches: [touch], pad: pad, time: ProcessInfo.processInfo.systemUptime)
            wait(0.008)
            // The slide begins at the first frame past the activation distance.
            let distance = hypot(touch.x - from.0, touch.y - from.1)
            if start == nil, distance >= EdgeRecognizer.Config().activationDistance { start = distance }
            if let start { afterFrame(distance - start) }
        }
        if lift { gestures.handle(device: 1, touches: [], pad: pad, time: ProcessInfo.processInfo.systemUptime) }
        wait(0.05)
    }

    private static func wait(_ seconds: Double) {
        RunLoop.main.run(until: Date().addingTimeInterval(seconds))
    }
}
#endif
