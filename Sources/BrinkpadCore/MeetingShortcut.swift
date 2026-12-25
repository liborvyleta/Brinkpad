import Foundation

/// The keys that meeting apps use for things macOS has no switch for.
public enum MeetingShortcut {
    public static let faceTime = "com.apple.FaceTime"
    private enum App { case teams, zoom, meet }

    private static let keys: [SystemAction: [App: String]] = [
        .camera: [.teams: "⇧⌘O", .zoom: "⇧⌘V", .meet: "⌘E"],
        .raiseHand: [.teams: "⇧⌘K", .zoom: "⌥Y", .meet: "⌃⌘H"],
        .shareScreen: [.teams: "⇧⌘E", .zoom: "⇧⌘S"],
        .leaveCall: [.teams: "⇧⌘H", .zoom: "⌘W"],
    ]

    /// - Parameters:
    ///   - bundleID: the app in front.
    ///   - windowTitle: its front window, which tells a meeting in a browser from other pages.
    /// - Returns: modifiers followed by one key, or nil when that app has no such shortcut.
    public static func keys(for action: SystemAction, bundleID: String, windowTitle: String?) -> String? {
        app(bundleID, windowTitle ?? "").flatMap { keys[action]?[$0] }
    }

    /// FaceTime has no key for the camera, but its button has a name for assistive apps.
    /// It can't raise a hand at all.
    public static func button(for action: SystemAction, bundleID: String) -> String? {
        bundleID == faceTime && action == .camera ? "toggleVideoButton" : nil
    }

    /// Whether the front window belongs to an app for calls.
    public static func isCall(bundleID: String, windowTitle: String?) -> Bool {
        bundleID == faceTime || app(bundleID, windowTitle ?? "") != nil
    }

    private static func app(_ bundleID: String, _ title: String) -> App? {
        if bundleID.hasPrefix("com.microsoft.teams") { return .teams }
        if bundleID == "us.zoom.xos" { return .zoom }
        // Meet installed from Chrome as an app of its own.
        if bundleID.hasPrefix("com.google.Chrome.app."), title.contains("Meet") { return .meet }
        guard browsers.contains(bundleID) else { return nil }
        if title.contains("Microsoft Teams") { return .teams }
        return title.hasPrefix("Meet ") || title.contains("Google Meet") ? .meet : nil
    }

    private static let browsers: Set = [
        "com.apple.Safari", "com.google.Chrome", "com.brave.Browser", "com.microsoft.edgemac",
        "company.thebrowser.Browser", "org.mozilla.firefox",
    ]
}
