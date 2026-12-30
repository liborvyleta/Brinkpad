import AppKit
import BrinkpadCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let store = PreferencesStore()
    private let gestures = GestureController()
    private let preview = TouchPreview()
    private var touches: TouchSource?
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private let status = AppStatus()
    private var updateItem: NSMenuItem?
    private var pauseItem: NSMenuItem?
    private var awakeItem: NSMenuItem?
    private var microphoneItem: NSMenuItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        gestures.apply(store.value)
        store.onChange = { [gestures] in
            gestures.apply($0)
            UpdateChecker.shared.setEnabled($0.checksForUpdates)
        }

        let source = TouchSource { [gestures] in gestures.handle(device: $0, touches: $1, pad: $2, time: $3) }
        source.onRestart = { [gestures] in gestures.reset() }
        source.start()
        touches = source

        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        workspace.addObserver(
            self, selector: #selector(didActivate), name: NSWorkspace.didActivateApplicationNotification, object: nil)

        addStatusItem()
        UpdateChecker.shared.setEnabled(store.value.checksForUpdates)
        if store.isFirstLaunch || CommandLine.arguments.contains("--settings") { openSettings() }
    }

    /// Opening the app again from Finder or Spotlight brings up Settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openSettings()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        Microphone.shared.restore()
    }

    @objc private func didWake() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [touches] in touches?.restart() }
    }

    @objc private func didActivate(_ notification: Notification) {
        if let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication {
            gestures.noteActivation(of: app)
        }
    }

    // MARK: Menu bar

    private func addStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

        let menu = NSMenu()
        updateItem = menu.addItem(withTitle: "", action: #selector(openUpdate), keyEquivalent: "")
        pauseItem = menu.addItem(withTitle: String(localized: "Pause"), action: #selector(togglePause), keyEquivalent: "")
        microphoneItem = menu.addItem(
            withTitle: String(localized: "Mute Microphone"), action: #selector(toggleMicrophone), keyEquivalent: "")
        awakeItem = menu.addItem(
            withTitle: String(localized: "Keep Mac Awake"), action: #selector(toggleAwake), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Settings…"), action: #selector(openSettings), keyEquivalent: ",")
        menu.addItem(.separator())
        menu.addItem(
            withTitle: String(localized: "Quit Brinkpad"), action: #selector(NSApplication.terminate), keyEquivalent: "q")
        for entry in menu.items where entry.action != #selector(NSApplication.terminate) { entry.target = self }
        item.menu = menu
        statusItem = item
        status.onChange = { [weak self] in self?.showPaused($0) }
        KeepAwake.shared.onChange = { [weak self] _ in self?.showState() }
        Microphone.shared.onChange = { [weak self] in self?.showState() }
        Microphone.shared.startObserving()
        UpdateChecker.shared.onChange = { [weak self] in self?.showState() }
        showState()
    }

    @objc private func openUpdate() { NSWorkspace.shared.open(UpdateChecker.page) }

    @objc private func toggleMicrophone() { ItemRunner.run(.microphone) }

    @objc private func toggleAwake() { KeepAwake.shared.toggle() }

    /// The icon shows what is easy to forget; a silent microphone matters most.
    private func showState() {
        let microphone = Microphone.shared.state, isAwake = KeepAwake.shared.isOn
        awakeItem?.state = isAwake ? .on : .off
        let symbol: String
        var description = "Brinkpad"
        switch microphone {
        case .muted:
            microphoneItem?.state = .on
            symbol = "mic.slash.fill"
            description += ", \(String(localized: "Microphone Off"))"
        case .mixed:
            microphoneItem?.state = .mixed
            symbol = "mic.fill"
            description += ", \(String(localized: "Some microphones are on"))"
        case .live, .unavailable:
            microphoneItem?.state = .off
            symbol = isAwake ? "cup.and.saucer.fill" : "rectangle.inset.filled"
        }
        var image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        if let version = UpdateChecker.shared.available {
            let title = String(localized: "Get Brinkpad \(version.description)…")
            updateItem?.title = title
            description += ", \(title)"
            image = image?.withDot
        }
        updateItem?.isHidden = UpdateChecker.shared.available == nil
        image?.accessibilityDescription = description
        statusItem?.button?.image = image
    }

    @objc private func togglePause() { status.isPaused.toggle() }

    private func showPaused(_ isPaused: Bool) {
        pauseItem?.state = isPaused ? .on : .off
        statusItem?.button?.appearsDisabled = isPaused
        gestures.setPaused(isPaused)
    }

    // MARK: Settings

    @objc private func openSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(
                rootView: SettingsView(store: store, preview: preview, status: status)))
            window.title = "Brinkpad"
            window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
            window.toolbarStyle = .unified
            window.titlebarSeparatorStyle = .none
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
        updatePreview()
    }

    /// Fingers are only drawn while someone can see them.
    private func updatePreview() {
        preview.touches = []
        guard settingsWindow?.occlusionState.contains(.visible) == true else { return gestures.setPreview(nil) }
        gestures.setPreview { [preview] touches, pad in
            MainActor.assumeIsolated {
                preview.touches = touches
                if preview.pad != pad { preview.pad = pad }
            }
        }
    }

    func windowDidChangeOcclusionState(_ notification: Notification) { updatePreview() }

    /// Settings take more memory than the rest of the app, so they don't stay around.
    func windowWillClose(_ notification: Notification) {
        let window = settingsWindow
        settingsWindow = nil
        updatePreview()
        DispatchQueue.main.async {
            window?.delegate = nil
            window?.contentViewController = nil
        }
    }
}

extension NSImage {
    /// The symbol with a dot in its corner, like the badge of an app that wants attention.
    var withDot: NSImage {
        let radius = 2.75, gap = 1.5, size = NSSize(width: size.width + 2, height: size.height + 2)
        let image = NSImage(size: size, flipped: false) { _ in
            self.draw(in: NSRect(origin: .zero, size: self.size))
            let center = NSPoint(x: size.width - radius, y: size.height - radius)
            func circle(_ radius: Double) -> NSBezierPath {
                NSBezierPath(ovalIn: NSRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
            }
            NSGraphicsContext.current?.compositingOperation = .destinationOut
            circle(radius + gap).fill()
            NSGraphicsContext.current?.compositingOperation = .sourceOver
            circle(radius).fill()
            return true
        }
        image.isTemplate = true
        return image
    }
}
