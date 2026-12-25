import AppKit
import BrinkpadCore

/// Names, icons and actions of strip items.
@MainActor
enum ItemRunner {
    // MARK: Presentation

    static func title(_ item: StripItem) -> String {
        if !item.title.isEmpty { return item.title }
        switch item.kind {
        case .app(let id):
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return id }
            return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        case .file(let path): return FileManager.default.displayName(atPath: path)
        case .link(let link): return URL(string: link)?.host() ?? link
        case .shortcut(let name): return name
        case .keys(let combo): return combo.label
        case .system(let action): return title(action)
        }
    }

    static func title(_ action: SystemAction) -> String {
        switch action {
        case .playPause: return String(localized: "Play or Pause")
        case .nextTrack: return String(localized: "Next Track")
        case .previousTrack: return String(localized: "Previous Track")
        case .mute: return String(localized: "Mute")
        case .screenshot: return String(localized: "Screenshot")
        case .missionControl: return String(localized: "Mission Control")
        case .sleepDisplay: return String(localized: "Turn Off Display")
        case .keepAwake: return String(localized: "Keep Mac Awake")
        case .microphone: return String(localized: "Mute Microphone")
        case .camera: return String(localized: "Camera On or Off")
        case .background: return String(localized: "Blur Background")
        case .raiseHand: return String(localized: "Raise Hand")
        case .shareScreen: return String(localized: "Share Screen")
        case .leaveCall: return String(localized: "Leave Call")
        }
    }

    enum Icon {
        case image(NSImage)
        case symbol(String)
        /// Keys, drawn as they are written: ⇧⌘T.
        case keys(String)
    }

    static func icon(_ item: StripItem) -> Icon {
        switch item.kind {
        case .app(let id):
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else {
                return .symbol("questionmark.app.dashed")
            }
            return .image(NSWorkspace.shared.icon(forFile: url.path))
        case .file(let path): return .image(NSWorkspace.shared.icon(forFile: path))
        case .link: return .symbol("globe")
        case .shortcut: return .symbol("square.2.layers.3d.fill")
        case .keys(let combo): return .keys(combo.label)
        case .system(let action): return .symbol(symbol(action))
        }
    }

    static func symbol(_ action: SystemAction) -> String {
        switch action {
        case .playPause: return "playpause.fill"
        case .nextTrack: return "forward.fill"
        case .previousTrack: return "backward.fill"
        case .mute: return "speaker.slash.fill"
        case .screenshot: return "camera.viewfinder"
        case .missionControl: return "rectangle.3.group.fill"
        case .sleepDisplay: return "moon.fill"
        case .keepAwake: return "cup.and.saucer.fill"
        case .microphone: return "mic.slash.fill"
        case .camera: return "video.fill"
        case .background: return "person.and.background.dotted"
        case .raiseHand: return "hand.raised.fill"
        case .shareScreen: return "rectangle.inset.filled.and.person.filled"
        case .leaveCall: return "phone.down.fill"
        }
    }

    // MARK: Running

    static func run(_ item: StripItem) {
        switch item.kind {
        case .app(let id):
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return NSSound.beep() }
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
        case .file(let path):
            if !NSWorkspace.shared.open(URL(fileURLWithPath: path)) { NSSound.beep() }
        case .link(let link):
            guard let url = URL(string: link), NSWorkspace.shared.open(url) else { return NSSound.beep() }
        case .shortcut(let name):
            launch("/usr/bin/shortcuts", ["run", name])
        case .keys(let combo):
            press(combo)
        case .system(let action):
            run(action)
        }
    }

    static func run(_ action: SystemAction) {
        switch action {
        case .playPause: media(2)
        case .nextTrack: media(4)
        case .previousTrack: media(5)
        case .mute:
            let volume = VolumeControl()
            volume.setMuted(!volume.isMuted)
        case .screenshot: launch("/usr/bin/open", ["-b", "com.apple.screenshot.launcher"])
        case .missionControl: launch("/usr/bin/open", ["-b", "com.apple.exposelauncher"])
        case .sleepDisplay: launch("/usr/bin/pmset", ["displaysleepnow"])
        case .keepAwake: KeepAwake.shared.toggle()
        case .microphone: Overlay.shared.showMicrophone(isMuted: Microphone.shared.toggle())
        case .camera, .raiseHand, .shareScreen, .leaveCall: pressMeetingShortcut(for: action)
        case .background: toggleBackgroundBlur()
        }
    }

    /// macOS can't switch off a camera that another app uses, so this presses the app's own keys or button.
    private static func pressMeetingShortcut(for action: SystemAction) {
        guard canPressKeys else { return requestKeyAccess() }
        let app = NSWorkspace.shared.frontmostApplication, id = app?.bundleIdentifier ?? ""
        if let app, let button = MeetingShortcut.button(for: action, bundleID: id) {
            Task {
                let isPressed = await AppButton.press(button, in: app)
                let text = isPressed ? title(action) : String(localized: "Nothing to switch in this app")
                Overlay.shared.showMessage(text, symbol: symbol(action))
            }
            return
        }
        if action == .raiseHand, id == MeetingShortcut.faceTime {
            return Overlay.shared.showMessage(String(localized: "FaceTime can’t raise a hand"), symbol: symbol(action))
        }
        guard let app,
              let keys = MeetingShortcut.keys(for: action, bundleID: id, windowTitle: windowTitle(of: app)),
              let combo = KeyCombo(keys)
        else { return Overlay.shared.showMessage(String(localized: "Nothing to switch in this app"), symbol: symbol(action)) }
        press(combo)
        Overlay.shared.showMessage(title(action), symbol: symbol(action))
    }

    /// Teams has no key for this any more and Zoom and Meet never had one, but macOS can blur in all of them.
    private static func toggleBackgroundBlur() {
        let symbol = symbol(.background)
        guard let app = NSWorkspace.shared.frontmostApplication, let id = app.bundleIdentifier,
              MeetingShortcut.isCall(bundleID: id, windowTitle: windowTitle(of: app))
        else { return Overlay.shared.showMessage(String(localized: "Nothing to switch in this app"), symbol: symbol) }
        switch BackgroundBlur.toggle(for: id) {
        case true?: Overlay.shared.showMessage(String(localized: "Blur On"), symbol: symbol)
        case false?: Overlay.shared.showMessage(String(localized: "Blur Off"), symbol: symbol)
        case nil: Overlay.shared.showMessage(String(localized: "Not available"), symbol: symbol)
        }
    }

    private static func windowTitle(of app: NSRunningApplication) -> String? {
        let element = AXUIElementCreateApplication(app.processIdentifier)
        var window: CFTypeRef?, title: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXFocusedWindowAttribute as CFString, &window) == .success,
              let window, CFGetTypeID(window) == AXUIElementGetTypeID(),
              AXUIElementCopyAttributeValue(window as! AXUIElement, kAXTitleAttribute as CFString, &title) == .success
        else { return nil }
        return title as? String
    }

    private static func launch(_ path: String, _ arguments: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { NSSound.beep() }
    }

    private static let sendMediaCommand: (@convention(c) (Int32, CFDictionary?) -> Bool)? =
        PrivateFramework("MediaRemote").function("MRMediaRemoteSendCommand")

    private static func media(_ command: Int32) {
        if sendMediaCommand?(command, nil) != true { NSSound.beep() }
    }

    // MARK: Keyboard shortcuts

    static func pressesKeys(_ kind: StripItem.Kind) -> Bool {
        switch kind {
        case .keys: return true
        case .system(let action): return action.isMeetingShortcut
        default: return false
        }
    }

    /// Only pressing keys needs Accessibility access; everything else works without it.
    static var canPressKeys: Bool { AXIsProcessTrusted() }

    static func requestKeyAccess() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    private static func press(_ combo: KeyCombo) {
        guard canPressKeys else { return requestKeyAccess() }
        let flags = CGEventFlags(rawValue: UInt64(combo.modifiers))
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: combo.keyCode, keyDown: down)
            event?.flags = flags
            event?.post(tap: .cghidEventTap)
        }
    }

    /// Names of the user's shortcuts from the Shortcuts app.
    static func shortcutNames() async -> [String] {
        await Task.detached {
            let process = Process(), pipe = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            process.arguments = ["list"]
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
            guard (try? process.run()) != nil else { return [] }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init).sorted()
        }.value
    }
}
