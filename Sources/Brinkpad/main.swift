import AppKit

MainActor.assumeIsolated {
    if CommandLine.arguments.contains("--diagnose") {
        Diagnostics.run()
        exit(0)
    }
    // For scripts: turns "Open at login" on.
    if CommandLine.arguments.contains("--open-at-login") {
        let on = LoginItem.set(true)
        print("Open at login:", on ? "on" : "refused by macOS")
        exit(on ? 0 : 1)
    }
    #if DEBUG
    if let index = CommandLine.arguments.firstIndex(of: "--snapshots"), CommandLine.arguments.count > index + 1 {
        Snapshots.write(to: CommandLine.arguments[index + 1])
        exit(0)
    }
    if let index = CommandLine.arguments.firstIndex(of: "--indicators"), CommandLine.arguments.count > index + 1 {
        Snapshots.writeIndicators(to: CommandLine.arguments[index + 1])
        exit(0)
    }
    if CommandLine.arguments.contains("--simulate") {
        exit(Simulation.run() ? 0 : 1)
    }
    #endif

    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
}
