import BrinkpadCore
import Foundation

/// Asks GitHub once a day for the number of the newest version. This is the only
/// place where Brinkpad goes online, and it never downloads or installs anything.
@MainActor
final class UpdateChecker: ObservableObject {
    static let shared = UpdateChecker()
    static let page = AppInfo.website.appending(path: "releases/latest")

    /// A version newer than this one.
    @Published private(set) var available: Version? {
        didSet { if available != oldValue { onChange?() } }
    }
    var onChange: (() -> Void)?

    /// Missing when Brinkpad runs outside its app bundle, for example in tests.
    private let current = Version(AppInfo.version)
    private var scheduler: NSBackgroundActivityScheduler?
    private let defaults = UserDefaults.standard
    private static let day = 24 * 60 * 60.0

    func setEnabled(_ enabled: Bool) {
        guard current != nil, enabled != (scheduler != nil) else { return }
        guard enabled else {
            scheduler?.invalidate()
            scheduler = nil
            available = nil
            return
        }
        // macOS picks a moment when the Mac is awake and not busy. Asking more
        // often than once a day only matters after a day without a connection.
        let scheduler = NSBackgroundActivityScheduler(identifier: "io.github.liborvyleta.brinkpad.updates")
        scheduler.repeats = true
        scheduler.interval = Self.day / 4
        scheduler.schedule { done in
            Task { @MainActor in
                await UpdateChecker.shared.checkIfDue()
                done(.finished)
            }
        }
        self.scheduler = scheduler
        compare(with: defaults.string(forKey: "latestVersion"))
        Task { await checkIfDue() }
    }

    private func checkIfDue() async {
        let last = defaults.double(forKey: "lastUpdateCheck"), now = Date().timeIntervalSince1970
        // A clock that was set back must not stop the checks.
        guard scheduler != nil, last > now || now - last > Self.day * 0.9, let latest = await Self.latest(),
              scheduler != nil
        else { return }
        defaults.set(now, forKey: "lastUpdateCheck")
        defaults.set(latest, forKey: "latestVersion")
        compare(with: latest)
    }

    private func compare(with latest: String?) {
        guard let current, let latest = latest.flatMap(Version.init) else { return }
        available = latest > current ? latest : nil
    }

    private static func latest() async -> String? {
        struct Release: Decodable { let tag_name: String }
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/liborvyleta/Brinkpad/releases/latest")!)
        // The system would add the version of macOS and the language of the user.
        request.setValue("Brinkpad", forHTTPHeaderField: "User-Agent")
        request.setValue("en", forHTTPHeaderField: "Accept-Language")
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200
        else { return nil }
        return try? JSONDecoder().decode(Release.self, from: data).tag_name
    }

    #if DEBUG
    /// For pictures of the interface.
    func pretend(_ version: String?) { available = version.flatMap(Version.init) }
    #endif
}
