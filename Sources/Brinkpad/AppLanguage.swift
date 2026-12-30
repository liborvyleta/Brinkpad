import AppKit

/// Uses the same per-app setting as System Settings → Language & Region.
@MainActor
enum AppLanguage {
    private static let key = "AppleLanguages"

    static var available: [String] {
        Bundle.main.localizations.filter { $0 != "Base" }.sorted { name($0) < name($1) }
    }

    /// nil follows the system.
    static var current: String? {
        let domain = Bundle.main.bundleIdentifier.flatMap(UserDefaults.standard.persistentDomain)
        guard let chosen = (domain?[key] as? [String])?.first else { return nil }
        let expanded = Locale(identifier: chosen).language.maximalIdentifier
        return available.first { chosen == $0 || expanded == $0 || expanded.hasPrefix($0 + "-") }
    }

    /// Each language in its own name.
    static func name(_ code: String) -> String {
        let locale = Locale(identifier: code)
        return locale.localizedString(forIdentifier: code)?.capitalized(with: locale) ?? code
    }

    static func change(to code: String?) {
        guard code != current else { return }
        if let code {
            UserDefaults.standard.set([code], forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
        restart()
    }

    private static func restart() {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        // Waits for this copy to quit, then opens a new one with Settings in front.
        process.arguments = [
            "-c", #"while kill -0 "$1" 2>/dev/null; do sleep 0.1; done; open "$0" --args --settings"#,
            Bundle.main.bundlePath, String(ProcessInfo.processInfo.processIdentifier),
        ]
        guard (try? process.run()) != nil else { return NSSound.beep() }
        NSApp.terminate(nil)
    }
}
