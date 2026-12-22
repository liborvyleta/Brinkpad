import Foundation

/// The keys that meeting apps use for things macOS has no switch for.
public struct MeetingShortcut: Equatable, Sendable {
    /// Pressed together with ⌘.
    public var key: String
    public var shift: Bool

    /// - Parameters:
    ///   - bundleID: the app in front.
    ///   - windowTitle: its front window, which tells a meeting in a browser from other pages.
    /// - Returns: nil when that app isn't a meeting app or has no such shortcut.
    public init?(for action: SystemAction, bundleID: String, windowTitle: String?) {
        let title = windowTitle ?? ""
        let isTeams = bundleID.hasPrefix("com.microsoft.teams")
            || Self.browsers.contains(bundleID) && title.contains("Microsoft Teams")
        let isMeet = Self.browsers.contains(bundleID) && !isTeams
            && (title.hasPrefix("Meet ") || title.contains("Google Meet"))
            || bundleID.hasPrefix("com.google.Chrome.app.") && title.contains("Meet")
        switch action {
        case .camera where isTeams: (key, shift) = ("O", true)
        case .camera where bundleID == "us.zoom.xos": (key, shift) = ("V", true)
        case .camera where isMeet: (key, shift) = ("E", false)
        case .background where isTeams: (key, shift) = ("P", true)
        default: return nil
        }
    }

    private static let browsers: Set = [
        "com.apple.Safari", "com.google.Chrome", "com.brave.Browser", "com.microsoft.edgemac",
        "company.thebrowser.Browser", "org.mozilla.firefox",
    ]
}
