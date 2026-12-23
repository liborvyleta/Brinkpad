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
    private var pauseItem: NSMenuItem?
    private var awakeItem: NSMenuItem?
    private var microphoneItem: NSMenuItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        gestures.apply(store.value)
        store.onChange = { [gestures] in gestures.apply($0) }

        let source = TouchSource { [gestures] in gestures.handle(device: $0, touches: $1, pad: $2, time: $3) }
        source.onRestart = { [gestures] in gestures.reset() }
        source.start()
        touches = source

        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        workspace.addObserver(
            self, selector: #selector(didActivate), name: NSWorkspace.didActivateApplicationNotification, object: nil)

        addStatusItem()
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
        Microphone.shared.onChange = { [weak self] _ in self?.showState() }
        Microphone.shared.startObserving()
        showState()
    }

    @objc private func toggleMicrophone() { ItemRunner.run(.microphone) }

    @objc private func toggleAwake() { KeepAwake.shared.toggle() }

    /// The icon shows what is easy to forget; a silent microphone matters most.
    private func showState() {
        let isMuted = Microphone.shared.isMuted, isAwake = KeepAwake.shared.isOn
        microphoneItem?.state = isMuted ? .on : .off
        awakeItem?.state = isAwake ? .on : .off
        let symbol = isMuted ? "mic.slash.fill" : isAwake ? "cup.and.saucer.fill" : "rectangle.inset.filled"
        statusItem?.button?.image = NSImage(
            systemSymbolName: symbol,
            accessibilityDescription: isMuted ? "Brinkpad, \(String(localized: "Microphone Off"))" : "Brinkpad")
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
