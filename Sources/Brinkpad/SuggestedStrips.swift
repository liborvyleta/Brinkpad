import AppKit
import BrinkpadCore

/// Ready-made strips for common apps, built from their standard shortcuts.
@MainActor
enum SuggestedStrips {
    static func items(for bundleID: String) -> [StripItem]? {
        switch bundleID {
        case "com.apple.Safari", "com.google.Chrome", "com.brave.Browser", "com.microsoft.edgemac",
             "company.thebrowser.Browser", "org.mozilla.firefox":
            return [
                key(33, "[", .command, String(localized: "Back")),
                key(30, "]", .command, String(localized: "Forward")),
                key(17, "T", .command, String(localized: "New Tab")),
                key(17, "T", [.command, .shift], String(localized: "Reopen Closed Tab")),
                key(48, "⇥", [.control, .shift], String(localized: "Previous Tab")),
                key(48, "⇥", .control, String(localized: "Next Tab")),
                key(13, "W", .command, String(localized: "Close Tab")),
            ]
        case "com.apple.finder":
            return [
                key(33, "[", .command, String(localized: "Back")),
                key(45, "N", [.command, .shift], String(localized: "New Folder")),
                key(17, "T", .command, String(localized: "New Tab")),
                key(4, "H", [.command, .shift], String(localized: "Home Folder")),
                key(37, "L", [.command, .option], String(localized: "Downloads")),
                key(47, ".", [.command, .shift], String(localized: "Show Hidden Files")),
            ]
        case "com.microsoft.VSCode":
            return [
                key(35, "P", .command, String(localized: "Go to File")),
                key(35, "P", [.command, .shift], String(localized: "Command Palette")),
                key(11, "B", .command, String(localized: "Sidebar")),
                key(38, "J", .command, String(localized: "Panel")),
                key(3, "F", [.command, .shift], String(localized: "Search in Files")),
                key(1, "S", .command, String(localized: "Save")),
            ]
        case "com.apple.dt.Xcode":
            return [
                key(15, "R", .command, String(localized: "Run")),
                key(47, ".", .command, String(localized: "Stop")),
                key(11, "B", .command, String(localized: "Build")),
                key(32, "U", .command, String(localized: "Test")),
                key(31, "O", [.command, .shift], String(localized: "Go to File")),
            ]
        default:
            return nil
        }
    }

    /// - Parameter code: the key on a US keyboard, used when the layout doesn't have the character.
    private static func key(
        _ code: UInt16, _ character: String, _ modifiers: NSEvent.ModifierFlags, _ title: String
    ) -> StripItem {
        let combo = KeyCombo(
            keyCode: KeyboardLayout.keyCode(for: character) ?? code, modifiers: modifiers.rawValue, label: modifiers.symbols + character)
        return StripItem(kind: .keys(combo), title: title)
    }
}

extension KeyCombo {
    /// From the way macOS writes them, such as ⇧⌘T.
    init?(_ label: String) {
        guard let key = label.last, let code = KeyboardLayout.keyCode(for: String(key)) else { return nil }
        let modifiers = NSEvent.ModifierFlags.written.filter { label.dropLast().contains($0.1) }.map(\.0)
        self.init(keyCode: code, modifiers: NSEvent.ModifierFlags(modifiers).rawValue, label: label)
    }
}

extension NSEvent.ModifierFlags {
    static let written: [(NSEvent.ModifierFlags, String)] = [
        (.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘"),
    ]

    /// In the order macOS writes them.
    var symbols: String {
        Self.written.filter { contains($0.0) }.map(\.1).joined()
    }
}
