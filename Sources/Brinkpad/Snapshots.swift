#if DEBUG
import AppKit
import BrinkpadCore
import SwiftUI

/// Renders the interface to PNG files for the README and for reviewing changes.
@MainActor
enum Snapshots {
    static func write(to directory: String) {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.activate(ignoringOtherApps: true)
        app.applicationIconImage = NSImage(contentsOfFile: "Resources/AppIcon.icns")
        let store = PreferencesStore(persists: false)
        let preview = TouchPreview()
        preview.touches = [Touch(id: 1, x: 116.5, y: 52, diameter: 9)]
        store.value.setupDismissed = true
        store.value.corners = [.topLeft: .microphone]
        let entries = store.value.strip.map(GestureController.entry)

        for dark in [false, true] {
            app.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            let suffix = dark ? "-dark" : ""
            func save(_ view: some View, _ name: String, window: Bool = false) {
                render(view.environment(\.controlActiveState, .key), to: "\(directory)/\(name)\(suffix).png", window: window)
            }
            for (pane, name) in [(SettingsPane.trackpad, "trackpad"), (.strip, "strip-settings"),
                                 (.general, "general"), (.about, "about")] {
                save(SettingsView(store: store, preview: preview, status: AppStatus(), pane: pane), name, window: true)
            }
            save(LevelView(level: 0.62, action: .volume, isVertical: true).padding(24), "volume")
            save(LevelView(level: 0.4, action: .keyboardLight, isVertical: false).padding(24), "keyboard")
            for (muted, name) in [(true, "microphone-off"), (false, "microphone-on")] {
                save(MicrophoneView(isMuted: muted).padding(24), name)
            }
            save(LevelView(level: nil, action: .volume, isVertical: true).padding(24), "unavailable")
            save(
                StripView(entries: entries, selected: 1)
                    .padding(.horizontal, 60).padding(.vertical, 36)
                    .background(
                        LinearGradient(
                            colors: dark ? [.indigo, .black] : [.cyan, .indigo.opacity(0.7)],
                            startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: .rect(cornerRadius: 24, style: .continuous)),
                "strip")
            save(StripView(entries: entries, selected: nil).padding(24), "strip-cancel")
            save(StripView(entries: [], selected: nil).padding(24), "strip-empty")
        }
    }

    /// The macOS-style indicator on the canvas of the original window, for comparing pixels.
    static func writeIndicators(to directory: String) {
        let levels: [(EdgeAction, [Double])] = [
            (.keyboardLight, [0, 0.312, 0.469, 0.609]), (.volume, [0, 0.312, 0.359, 0.641, 0.703]),
            (.brightness, [0.313, 0.375, 0.469, 0.531]),
        ]
        for (action, values) in levels {
            for level in values {
                let renderer = ImageRenderer(
                    content: SystemLevelView(level: level, action: action)
                        .padding(.top, 10)
                        .frame(width: 367, height: 151, alignment: .top))
                renderer.scale = 2
                guard let image = renderer.cgImage else { continue }
                let name = String(format: "%@ %.3f.png", action.rawValue, level)
                try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?
                    .write(to: URL(fileURLWithPath: "\(directory)/\(name)"))
            }
        }
    }

    private static func render(_ view: some View, to path: String, window titled: Bool) {
        let host = NSHostingView(rootView: view)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: host.fittingSize),
            styleMask: titled ? [.titled, .closable, .miniaturizable, .fullSizeContentView] : [.borderless], backing: .buffered, defer: false)
        window.title = "Brinkpad"
        window.titlebarSeparatorStyle = .none
        window.isReleasedWhenClosed = false
        if !titled {
            window.isOpaque = false
            window.backgroundColor = .clear
        }
        window.contentView = host
        // The sharpest screen gives the best pictures.
        if let screen = NSScreen.screens.max(by: { $0.backingScaleFactor < $1.backingScaleFactor }) {
            window.setFrameOrigin(NSPoint(
                x: screen.frame.midX - window.frame.width / 2, y: screen.frame.midY - window.frame.height / 2))
        }
        window.makeKeyAndOrderFront(nil)
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        // The window server draws glass and sidebars, so ask it for the picture.
        let capture = Process()
        capture.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        capture.arguments = ["-x", "-o", "-l\(window.windowNumber)", path]
        try? capture.run()
        capture.waitUntilExit()
        window.orderOut(nil)
    }
}
#endif
