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
        item.button?.image = NSImage(
            systemSymbolName: "rectangle.inset.filled", accessibilityDescription: "Brinkpad")

        let menu = NSMenu()
        pauseItem = menu.addItem(withTitle: String(localized: "Pause"), action: #selector(togglePause), keyEquivalent: "")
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
        KeepAwake.shared.onChange = { [weak self] in self?.showAwake($0) }
    }

    @objc private func toggleAwake() { KeepAwake.shared.toggle() }

    private func showAwake(_ on: Bool) {
        awakeItem?.state = on ? .on : .off
        statusItem?.button?.image = NSImage(
            systemSymbolName: on ? "cup.and.saucer.fill" : "rectangle.inset.filled",
            accessibilityDescription: "Brinkpad")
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
        gestures.setPreview { [preview] touches, pad in
            MainActor.assumeIsolated {
                preview.touches = touches
                if preview.pad != pad { preview.pad = pad }
            }
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        gestures.setPreview(nil)
        preview.touches = []
    }
}
