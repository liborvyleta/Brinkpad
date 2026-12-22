import AppKit
import BrinkpadCore

@MainActor
final class PreferencesStore: ObservableObject {
    private static let key = "preferences"

    @Published var value: Preferences {
        didSet {
            guard value != oldValue else { return }
            if persists, let data = try? JSONEncoder().encode(value) {
                UserDefaults.standard.set(data, forKey: Self.key)
            }
            onChange?(value)
        }
    }

    var onChange: ((Preferences) -> Void)?
    let isFirstLaunch: Bool
    private let persists: Bool

    /// - Parameter persists: false gives a store with default settings that never touches the disk.
    init(persists: Bool = true) {
        self.persists = persists
        if persists, let data = UserDefaults.standard.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode(Preferences.self, from: data) {
            value = saved
            isFirstLaunch = false
        } else {
            var fresh = Preferences()
            fresh.strip = Self.defaultStrip()
            value = fresh
            isFirstLaunch = true
            if persists, let data = try? JSONEncoder().encode(fresh) {
                UserDefaults.standard.set(data, forKey: Self.key)
            }
        }
    }

    static func defaultStrip() -> [StripItem] {
        let apps = ["com.apple.finder", "com.apple.Safari", "com.apple.mail", "com.apple.iCal", "com.apple.Notes"]
            .filter { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) != nil }
            .map { StripItem(kind: .app(bundleID: $0)) }
        return apps + [.playPause, .screenshot, .missionControl].map { StripItem(kind: .system($0)) }
    }
}
