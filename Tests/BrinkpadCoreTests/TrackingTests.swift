import XCTest
@testable import BrinkpadCore

final class TrackingTests: XCTestCase {
    func testFullTravelCoversTheRange() {
        var t = LevelTracker(level: 0)
        for _ in 0..<60 { _ = t.move(by: 1, sensitivity: 1, steps: nil) }
        XCTAssertEqual(t.level, 1, accuracy: 0.0001)
    }

    func testTicksOncePerStepAndAtTheLimit() {
        var t = LevelTracker(level: 0)
        var steps = 0, limits = 0
        for _ in 0..<700 {
            switch t.move(by: 0.1, sensitivity: 1, steps: nil) {
            case .step: steps += 1
            case .limit: limits += 1
            case .none: break
            }
        }
        XCTAssertEqual(steps, 15)
        XCTAssertEqual(limits, 1)
    }

    func testTurningBackAtTheLimitRespondsImmediately() {
        var t = LevelTracker(level: 0.9)
        _ = t.move(by: 100, sensitivity: 1, steps: nil)
        _ = t.move(by: -6, sensitivity: 1, steps: nil)
        XCTAssertEqual(t.level, 0.9, accuracy: 0.0001)
    }

    func testStepsLandOnWholeSegments() {
        var t = LevelTracker(level: 0.5)
        var levels = [t.level]
        for _ in 0..<150 where t.move(by: 0.1, sensitivity: 1, steps: 16) != .none { levels.append(t.level) }
        XCTAssertEqual(levels, [8, 9, 10, 11, 12].map { $0 / 16 })
    }

    func testFirstStepFromBetweenSegmentsGoesTheRightWay() {
        var up = LevelTracker(level: 0.21), down = LevelTracker(level: 0.21)
        while up.move(by: 0.1, sensitivity: 1, steps: 16) == .none {}
        while down.move(by: -0.1, sensitivity: 1, steps: 16) == .none {}
        XCTAssertEqual(up.level, 4 / 16)
        XCTAssertEqual(down.level, 2 / 16)
    }

    func testStepsReachBothEnds() {
        var t = LevelTracker(level: 0.3)
        var last = LevelTracker.Tick.none
        for _ in 0..<60 { let tick = t.move(by: 1, sensitivity: 1, steps: 16); if tick != .none { last = tick } }
        XCTAssertEqual(t.level, 1)
        XCTAssertEqual(last, .limit)
        for _ in 0..<60 { _ = t.move(by: -1, sensitivity: 1, steps: 16) }
        XCTAssertEqual(t.level, 0)
    }

    func testStripReachesEveryItem() {
        for count in 1...Preferences.maxStripItems {
            var s = StripSelector(count: count, fraction: 0)!
            var seen: Set = [s.index]
            for i in 0...1000 {
                _ = s.move(to: Double(i) / 1000)
                seen.insert(s.index)
            }
            XCTAssertEqual(seen.count, count)
            XCTAssertEqual(s.index, count - 1)
        }
    }

    func testStripDoesNotFlickerOnABoundary() {
        var s = StripSelector(count: 2, fraction: 0.4)!
        XCTAssertFalse(s.move(to: 0.51))
        XCTAssertTrue(s.move(to: 0.6))
        XCTAssertFalse(s.move(to: 0.49))
        XCTAssertEqual(s.index, 1)
    }

    func testEmptyStripHasNoSelection() {
        XCTAssertNil(StripSelector(count: 0, fraction: 0.5))
    }

    func testPreferencesRoundTrip() throws {
        var p = Preferences()
        p[.top] = .none
        p.strip = [
            StripItem(kind: .app(bundleID: "com.apple.finder")),
            StripItem(kind: .keys(KeyCombo(keyCode: 17, modifiers: 1 << 20, label: "⌘T")), title: "New Tab"),
        ]
        p.corners = [.topLeft: StripItem(kind: .system(.microphone))]
        p.appStrips["com.apple.Safari"] = [StripItem(kind: .system(.mute))]
        let copy = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(p))
        XCTAssertEqual(copy, p)
        XCTAssertEqual(p.activeEdges, [.left, .right, .bottom])
    }

    func testOldOrDamagedPreferencesFallBackPerField() throws {
        let json = #"{"left":"volume","right":"nonsense","edgeWidth":500}"#
        let p = try JSONDecoder().decode(Preferences.self, from: Data(json.utf8))
        XCTAssertEqual(p.left, .volume)
        XCTAssertEqual(p.right, .volume)
        XCTAssertEqual(p.edgeWidth, 12)
        XCTAssertEqual(p.indicator, .system)
        XCTAssertEqual(p.corners, [:])
    }

    func testCornerSets() {
        var p = Preferences()
        XCTAssertNil(p.cornerSet)
        for set in CornerSet.allCases {
            p.use(set)
            XCTAssertEqual(p.corners.count, 4)
            XCTAssertEqual(p.cornerSet, set)
        }
        p.corners[.topLeft] = StripItem(kind: .app(bundleID: "com.apple.finder"))
        XCTAssertNil(p.cornerSet)
        p.use(nil)
        XCTAssertTrue(p.corners.isEmpty)
    }

    func testMeetingShortcuts() {
        func keys(_ action: SystemAction, _ app: String, _ title: String? = nil) -> String? {
            MeetingShortcut.keys(for: action, bundleID: app, windowTitle: title)
        }
        XCTAssertEqual(keys(.camera, "com.microsoft.teams2"), "⇧⌘O")
        XCTAssertEqual(keys(.camera, "us.zoom.xos"), "⇧⌘V")
        XCTAssertEqual(keys(.camera, "com.google.Chrome", "Meet – abc-defg-hij"), "⌘E")
        XCTAssertEqual(keys(.camera, "com.apple.Safari", "Standup | Microsoft Teams"), "⇧⌘O")
        XCTAssertEqual(keys(.raiseHand, "us.zoom.xos"), "⌥Y")
        XCTAssertNil(keys(.leaveCall, "com.google.Chrome", "Meet – abc-defg-hij"))
        // Other pages and apps must never receive stray keys.
        XCTAssertNil(keys(.camera, "com.google.Chrome", "Meeting notes"))
        XCTAssertNil(keys(.camera, "com.google.Chrome"))
        XCTAssertNil(keys(.camera, "com.apple.TextEdit", "Google Meet"))
        XCTAssertNil(keys(.mute, "com.microsoft.teams2"))
    }

    func testFaceTimeHasAButtonOnlyForTheCamera() {
        for action in SystemAction.allCases {
            XCTAssertNil(MeetingShortcut.keys(for: action, bundleID: MeetingShortcut.faceTime, windowTitle: nil))
            let button = MeetingShortcut.button(for: action, bundleID: MeetingShortcut.faceTime)
            XCTAssertEqual(button, action == .camera ? "toggleVideoButton" : nil)
            XCTAssertNil(MeetingShortcut.button(for: action, bundleID: "us.zoom.xos"))
        }
    }

    func testKnowsCalls() {
        for id in ["com.microsoft.teams2", "us.zoom.xos", "com.apple.FaceTime"] {
            XCTAssertTrue(MeetingShortcut.isCall(bundleID: id, windowTitle: nil), id)
        }
        XCTAssertTrue(MeetingShortcut.isCall(bundleID: "com.google.Chrome", windowTitle: "Meet – abc-defg-hij"))
        XCTAssertFalse(MeetingShortcut.isCall(bundleID: "com.google.Chrome", windowTitle: "News"))
        XCTAssertFalse(MeetingShortcut.isCall(bundleID: "com.apple.TextEdit", windowTitle: "Google Meet"))
    }

    func testAppStripReplacesTheMainOne() {
        var p = Preferences()
        p.strip = [StripItem(kind: .system(.mute))]
        p.appStrips = ["a": [StripItem(kind: .system(.playPause))], "b": []]
        XCTAssertEqual(p.items(forApp: "a"), p.appStrips["a"])
        XCTAssertEqual(p.items(forApp: "b"), p.strip)
        XCTAssertEqual(p.items(forApp: nil), p.strip)
    }
}
