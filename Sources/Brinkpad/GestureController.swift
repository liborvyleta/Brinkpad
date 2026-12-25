import AppKit
import BrinkpadCore

/// Connects touches to recognizers and recognizers to actions.
///
/// Recognition runs on the touch thread under a lock; everything visible
/// happens on the main thread.
final class GestureController: @unchecked Sendable {
    private let lock = NSLock()
    private var recognizers: [UInt: EdgeRecognizer] = [:]
    private var config = EdgeRecognizer.Config()
    private var isPaused = false
    /// The app in front is on the list of paused apps.
    private var isSuspended = false
    private var ignoreWhileTyping = true
    private var activeDevice: UInt?
    /// Where the pointer was when the finger landed.
    private var pointer: CGPoint?
    /// Movement the main thread hasn't seen yet. Frames that arrive while it is
    /// busy are merged, so the indicator always jumps to the newest position.
    private var pendingMove: (delta: Double, position: EdgeRecognizer.Position)?
    private let writer = LevelWriter()
    private var previewHandler: (([Touch], PadSize) -> Void)?
    private var previewed: (fingers: Int, time: Double) = (0, 0)

    @MainActor private var overlay: Overlay { .shared }
    @MainActor private lazy var shield = ClickShield()
    /// The shield is up for the finger that is down now.
    private var isShielding = false
    /// The corner under that finger has reacted, so a click is on its way.
    private var hasTapped = false
    /// Replaced in simulations.
    var isButtonDown: () -> Bool = {
        CGEventSource.buttonState(.combinedSessionState, button: .left)
            || CGEventSource.buttonState(.combinedSessionState, button: .right)
    }
    @MainActor private var preferences = Preferences()
    @MainActor private var session: Session?
    @MainActor private var recentApps: [pid_t] = []

    private enum Session {
        case level(LevelControl, EdgeAction, PadEdge, LevelTracker)
        case strip([StripEntry], StripSelector?, cancelling: Bool, openedAt: Date)
        case unavailable
    }

    private let controls: [EdgeAction: LevelControl] = [
        .volume: VolumeControl(),
        .brightness: BrightnessControl(),
        .keyboardLight: KeyboardLightControl(),
    ]

    /// Lifting this soon after the strip appears is a slip, not a choice.
    private static let minimumStripTime = 0.12
    /// Pulling the finger this far from the edge cancels the strip.
    private static let cancelInset = 18.0

    // MARK: Configuration

    @MainActor func apply(_ preferences: Preferences) {
        self.preferences = preferences
        lock.withLock {
            config.edges = preferences.activeEdges
            config.corners = Set(preferences.corners.keys)
            config.cornersNeedPress = preferences.cornerPress
            config.cornerSize = preferences.cornerSize
            config.edgeWidth = preferences.edgeWidth
            ignoreWhileTyping = preferences.ignoreWhileTyping
            for key in recognizers.keys { recognizers[key]?.config = config }
        }
        updateSuspension()
    }

    @MainActor func setPaused(_ paused: Bool) {
        lock.withLock { isPaused = paused }
        reset()
    }

    /// Forgets all devices, for example after they were restarted.
    @MainActor func reset() {
        lock.withLock {
            recognizers.removeAll()
            activeDevice = nil
            pointer = nil
            isShielding = false
        }
        shield.lower()
        finish(cancelled: true)
    }

    /// Live touches for the picture in Settings. Called on the main thread.
    @MainActor func setPreview(_ handler: (([Touch], PadSize) -> Void)?) {
        lock.withLock { previewHandler = handler }
    }

    @MainActor func noteActivation(of app: NSRunningApplication) {
        recentApps.removeAll { $0 == app.processIdentifier }
        recentApps.insert(app.processIdentifier, at: 0)
        updateSuspension()
    }

    /// Games that use the whole trackpad say so in their Info.plist: `<key>BrinkpadPause</key><true/>`.
    static func needsTrackpad(_ app: NSRunningApplication?) -> Bool {
        app?.bundleURL.flatMap(Bundle.init(url:))?.object(forInfoDictionaryKey: "BrinkpadPause") as? Bool ?? false
    }

    @MainActor private func updateSuspension() {
        let front = NSWorkspace.shared.frontmostApplication
        let suspended = front?.bundleIdentifier.map(preferences.pausedApps.contains) ?? false || Self.needsTrackpad(front)
        let changed = lock.withLock {
            defer { isSuspended = suspended }
            return isSuspended != suspended
        }
        if changed { reset() }
    }

    // MARK: Touch thread

    func handle(device: UInt, touches: [Touch], pad: PadSize, time: Double) {
        lock.lock()
        let preview = previewHandler.flatMap { isPreviewDue(touches.count, time) ? $0 : nil }
        var event: EdgeRecognizer.Event?
        var shieldChange: Bool?
        if !isPaused, !isSuspended, activeDevice == nil || activeDevice == device {
            var recognizer = recognizers[device] ?? EdgeRecognizer(config: config)
            event = recognizer.process(touches, pad: pad, time: time, isBlocked: isBlocked, isPressed: isButtonDown)
            recognizers[device] = recognizer
            if case .tapped = event { hasTapped = true }
            if recognizer.isInCorner != isShielding {
                isShielding.toggle()
                if isShielding { hasTapped = false }
                shieldChange = isShielding
            }
        }
        switch event {
        case .landed: pointer = CGEvent(source: nil)?.location
        case .began: activeDevice = device
        case .ended: activeDevice = nil
        case .moved, .tapped, nil: break
        }
        var isMoveScheduled = false
        if case .moved(_, let delta, let position) = event {
            isMoveScheduled = pendingMove != nil
            pendingMove = ((pendingMove?.delta ?? 0) + delta, position)
        }
        let pinned = pointer, isTap = hasTapped
        lock.unlock()

        switch event {
        case .began, .moved: if let pinned { hold(pointerAt: pinned) }
        case .ended:
            if let pinned { hold(pointerAt: pinned) }
            // Warping briefly mutes pointer movement; this lifts that at once.
            CGAssociateMouseAndMouseCursorPosition(1)
        case .landed, .tapped, nil: break
        }

        if let shieldChange {
            // After a tap it stays a moment longer, because the click comes after the finger lifts.
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    shieldChange ? self.shield.raise() : self.shield.lower(after: isTap ? 0.4 : 0)
                }
            }
        }
        if let event, event != .landed, !isMoveScheduled {
            DispatchQueue.main.async { MainActor.assumeIsolated { self.perform(event) } }
        }
        if let preview {
            DispatchQueue.main.async { preview(touches, pad) }
        }
    }

    /// Trackpads report faster than screens draw. A finger that lands or lifts always counts.
    private func isPreviewDue(_ fingers: Int, _ time: Double) -> Bool {
        guard fingers != previewed.fingers || (fingers > 0 && abs(time - previewed.time) >= 0.015) else { return false }
        previewed = (fingers, time)
        return true
    }

    /// Keeps the pointer still during a slide. Needs no permission, unlike an event tap.
    private func hold(pointerAt point: CGPoint) {
        CGWarpMouseCursorPosition(point)
    }

    private func isBlocked() -> Bool {
        if isButtonDown() { return true }
        return ignoreWhileTyping
            && CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown) < 0.4
    }

    // MARK: Main thread

    @MainActor private func perform(_ event: EdgeRecognizer.Event) {
        switch event {
        case .landed: break
        case .began(let edge, let position): begin(edge, position)
        case .moved:
            let next = lock.withLock {
                defer { pendingMove = nil }
                return pendingMove
            }
            if let next { move(next.delta, next.position) }
        case .ended(_, let cancelled): finish(cancelled: cancelled)
        case .tapped(let corner):
            guard let item = preferences.corners[corner] else { return }
            tick(.levelChange)
            ItemRunner.run(item)
            // These show nothing of their own, or not at once.
            if case .system(let action) = item.kind, [.playPause, .nextTrack, .previousTrack, .mute, .keepAwake].contains(action) {
                overlay.showMessage(ItemRunner.title(action), symbol: ItemRunner.symbol(action))
            }
        }
    }

    @MainActor private func begin(_ edge: PadEdge, _ position: EdgeRecognizer.Position) {
        let action = preferences[edge]
        switch action {
        case .none: session = nil
        case .strip:
            let entries = stripEntries()
            let selector = StripSelector(count: entries.count, fraction: position.fraction)
            session = .strip(entries, selector, cancelling: false, openedAt: Date())
            overlay.showStrip(entries, selected: selector?.index, cancelling: false)
            tick(.alignment)
        case .volume, .brightness, .keyboardLight:
            writer.flush()
            guard let control = controls[action], let level = control.read() else {
                session = .unavailable
                overlay.showLevel(nil, of: action, at: edge, style: preferences.indicator)
                return
            }
            session = .level(control, action, edge, LevelTracker(level: level))
            overlay.showLevel(level, of: action, at: edge, style: preferences.indicator)
        }
    }

    @MainActor private func move(_ delta: Double, _ position: EdgeRecognizer.Position) {
        switch session {
        case .level(let control, let action, let edge, var tracker):
            let old = tracker.level
            // Hold ⌥ for four times finer control: quarter steps, as with ⇧⌥ and the keys.
            let isFine = CGEventSource.flagsState(.combinedSessionState).contains(.maskAlternate)
            let result = tracker.move(
                by: delta, sensitivity: preferences.sensitivity * (isFine ? 0.25 : 1),
                steps: preferences.steps ? LevelTracker.segments * (isFine ? 4 : 1) : nil)
            session = .level(control, action, edge, tracker)
            guard tracker.level != old else { return }
            writer.write(tracker.level, to: control)
            overlay.showLevel(tracker.level, of: action, at: edge, style: preferences.indicator)
            switch result {
            case .none: break
            case .step: tick(.alignment)
            case .limit: tick(.levelChange)
            }
        case .strip(let entries, var selector, let wasCancelling, let openedAt):
            let cancelling = position.inset > Self.cancelInset
            let changed = selector?.move(to: position.fraction) ?? false
            session = .strip(entries, selector, cancelling: cancelling, openedAt: openedAt)
            guard changed || cancelling != wasCancelling else { return }
            overlay.showStrip(entries, selected: selector?.index, cancelling: cancelling)
            tick(.alignment)
        case .unavailable, nil: break
        }
    }

    @MainActor private func finish(cancelled: Bool) {
        guard let session else { return }
        self.session = nil
        switch session {
        case .level, .unavailable: overlay.hide(after: 0.9)
        case .strip(let entries, let selector, let cancelling, let openedAt):
            overlay.hide(after: entries.isEmpty ? 1.5 : 0)
            guard !cancelled, !cancelling, let selector,
                  Date().timeIntervalSince(openedAt) >= Self.minimumStripTime
            else { return }
            tick(.levelChange)
            entries[selector.index].run()
        }
    }

    @MainActor private func tick(_ pattern: NSHapticFeedbackManager.FeedbackPattern) {
        guard preferences.haptics else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
    }

    @MainActor private func stripEntries() -> [StripEntry] {
        switch preferences.stripSource {
        case .items:
            let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
            return preferences.items(forApp: front).prefix(Preferences.maxStripItems).map(Self.entry)
        case .runningApps: return Self.runningApps(recent: recentApps)
        }
    }

    /// Open apps, the most recently used first.
    @MainActor static func runningApps(recent: [pid_t] = []) -> [StripEntry] {
        let rank = Dictionary(uniqueKeysWithValues: recent.enumerated().map { ($1, $0) })
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && !$0.isTerminated }
            .sorted { rank[$0.processIdentifier, default: .max] < rank[$1.processIdentifier, default: .max] }
            .prefix(Preferences.maxStripItems)
            .map { app in
                StripEntry(
                    id: String(app.processIdentifier), title: app.localizedName ?? "",
                    icon: app.icon.map { .image($0) } ?? .symbol("app"),
                    run: { bringForward(app) })
            }
    }

    @MainActor static func entry(_ item: StripItem) -> StripEntry {
        StripEntry(
            id: item.id.uuidString, title: ItemRunner.title(item), icon: ItemRunner.icon(item),
            run: { ItemRunner.run(item) })
    }

    /// Opening the app again also restores its windows, which activate() does not.
    @MainActor private static func bringForward(_ app: NSRunningApplication) {
        guard let url = app.bundleURL else {
            app.activate()
            return
        }
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }
}
