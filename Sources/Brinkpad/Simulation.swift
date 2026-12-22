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
        return passed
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
