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
}
