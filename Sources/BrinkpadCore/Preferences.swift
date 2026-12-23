import Foundation

public enum EdgeAction: String, Codable, CaseIterable, Sendable {
    case volume, brightness, keyboardLight, strip, none
}

public enum SystemAction: String, Codable, CaseIterable, Sendable {
    case playPause, nextTrack, previousTrack, mute, screenshot, missionControl, sleepDisplay, keepAwake
    case microphone, camera, raiseHand, background, shareScreen, leaveCall

    /// For calls and meetings.
    public static let meeting: [SystemAction] = [.microphone, .camera, .raiseHand, .background, .shareScreen, .leaveCall]
    /// Acts on the meeting app in front, mostly by pressing its keys.
    public var isMeetingShortcut: Bool { self != .microphone && Self.meeting.contains(self) }
}

/// Ready-made corners.
public enum CornerSet: CaseIterable, Sendable {
    case calls, music

    public var actions: [PadCorner: SystemAction] {
        switch self {
        case .calls:
            return [.topLeft: .microphone, .topRight: .camera, .bottomLeft: .raiseHand, .bottomRight: .background]
        case .music:
            return [.topLeft: .previousTrack, .topRight: .nextTrack, .bottomLeft: .playPause, .bottomRight: .mute]
        }
    }
}

public struct KeyCombo: Codable, Equatable, Sendable {
    public var keyCode: UInt16
    /// Raw value of NSEvent.ModifierFlags.
    public var modifiers: UInt
    /// Readable form, such as ⇧⌘T.
    public var label: String

    public init(keyCode: UInt16, modifiers: UInt, label: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.label = label
    }
}

public struct StripItem: Codable, Equatable, Identifiable, Sendable {
    public enum Kind: Codable, Equatable, Sendable {
        case app(bundleID: String)
        case file(path: String)
        case link(String)
        case shortcut(name: String)
        case keys(KeyCombo)
        case system(SystemAction)
    }

    public var id: UUID
    public var kind: Kind
    /// Custom name; when empty the app picks one.
    public var title: String

    public init(id: UUID = UUID(), kind: Kind, title: String = "") {
        self.id = id
        self.kind = kind
        self.title = title
    }
}

public enum StripSource: String, Codable, CaseIterable, Sendable {
    case items, runningApps
}

/// What appears on screen while a level changes.
public enum IndicatorStyle: String, Codable, CaseIterable, Sendable {
    /// In the look and place of the one macOS shows for the volume keys.
    case system
    /// A small bar next to the matching side of the screen.
    case edge
}

public struct Preferences: Codable, Equatable, Sendable {
    public static let maxStripItems = 10

    public var left = EdgeAction.brightness
    public var right = EdgeAction.volume
    public var top = EdgeAction.keyboardLight
    public var bottom = EdgeAction.strip

    /// What a tap in a corner does. Corners that aren't listed do nothing.
    public var corners: [PadCorner: StripItem] = [:]
    /// Corners wait for a press; otherwise a light touch is enough.
    public var cornerPress = true
    /// Side of the corners in millimetres.
    public var cornerSize = 13.0

    public var edgeWidth = 5.0
    public var sensitivity = 1.0
    /// Move by whole segments like the volume keys instead of smoothly.
    public var steps = true
    public var haptics = true
    public var ignoreWhileTyping = true

    public var stripSource = StripSource.items
    public var strip: [StripItem] = []
    /// Strips that replace the main one while an app is in front, by bundle ID.
    public var appStrips: [String: [StripItem]] = [:]

    public var indicator = IndicatorStyle.system
    /// Apps in which every edge is off, by bundle ID.
    public var pausedApps: [String] = []
    /// The setup hints in Settings were closed.
    public var setupDismissed = false
    public var checksForUpdates = true

    public init() {}

    public subscript(edge: PadEdge) -> EdgeAction {
        get {
            switch edge {
            case .left: return left
            case .right: return right
            case .top: return top
            case .bottom: return bottom
            }
        }
        set {
            switch edge {
            case .left: left = newValue
            case .right: right = newValue
            case .top: top = newValue
            case .bottom: bottom = newValue
            }
        }
    }

    /// The set of corners in use, or nil when they are off or arranged by hand.
    public var cornerSet: CornerSet? {
        CornerSet.allCases.first { set in
            corners.count == set.actions.count && set.actions.allSatisfy { corners[$0]?.kind == .system($1) }
        }
    }

    public mutating func use(_ set: CornerSet?) {
        corners = (set?.actions ?? [:]).mapValues { StripItem(kind: .system($0)) }
    }

    public var activeEdges: Set<PadEdge> {
        Set(PadEdge.allCases.filter { self[$0] != .none })
    }

    /// The items to show while the given app is in front.
    public func items(forApp bundleID: String?) -> [StripItem] {
        if let bundleID, let own = appStrips[bundleID], !own.isEmpty { return own }
        return strip
    }

    // Every field is optional on disk, so settings survive updates that add new ones.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            ((try? c.decodeIfPresent(T.self, forKey: key)) ?? nil) ?? fallback
        }
        let d = Preferences()
        left = read(.left, d.left)
        right = read(.right, d.right)
        top = read(.top, d.top)
        bottom = read(.bottom, d.bottom)
        corners = read(.corners, d.corners)
        cornerPress = read(.cornerPress, d.cornerPress)
        cornerSize = min(max(read(.cornerSize, d.cornerSize), 8), 20)
        edgeWidth = min(max(read(.edgeWidth, d.edgeWidth), 3), 12)
        sensitivity = min(max(read(.sensitivity, d.sensitivity), 0.5), 2)
        steps = read(.steps, d.steps)
        haptics = read(.haptics, d.haptics)
        ignoreWhileTyping = read(.ignoreWhileTyping, d.ignoreWhileTyping)
        stripSource = read(.stripSource, d.stripSource)
        strip = read(.strip, d.strip)
        appStrips = read(.appStrips, d.appStrips)
        indicator = read(.indicator, d.indicator)
        pausedApps = read(.pausedApps, d.pausedApps)
        setupDismissed = read(.setupDismissed, d.setupDismissed)
        checksForUpdates = read(.checksForUpdates, d.checksForUpdates)
    }
}
