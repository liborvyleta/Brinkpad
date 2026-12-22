import XCTest
@testable import BrinkpadCore

final class EdgeRecognizerTests: XCTestCase {
    private let pad = PadSize(width: 119, height: 80)

    /// Feeds one finger along a path, then lifts it. Frames are 8 ms apart.
    private func slide(
        _ r: inout EdgeRecognizer, _ points: [(Double, Double)], step: Double = 0.008,
        lift: Bool = true, blocked: Bool = false
    ) -> [EdgeRecognizer.Event] {
        var events: [EdgeRecognizer.Event] = []
        var time = 0.0
        for (x, y) in points {
            if let e = r.process([Touch(id: 1, x: x, y: y)], pad: pad, time: time, isBlocked: { blocked }) {
                events.append(e)
            }
            time += step
        }
        if lift, let e = r.process([], pad: pad, time: time) { events.append(e) }
        return events
    }

    private func edge(_ events: [EdgeRecognizer.Event]) -> PadEdge? {
        for case .began(let edge, _) in events { return edge }
        return nil
    }

    private func line(_ from: (Double, Double), _ to: (Double, Double), _ n: Int = 20) -> [(Double, Double)] {
        (0...n).map {
            let t = Double($0) / Double(n)
            return (from.0 + (to.0 - from.0) * t, from.1 + (to.1 - from.1) * t)
        }
    }

    func testEveryEdgeIsRecognized() {
        let cases: [(PadEdge, (Double, Double), (Double, Double))] = [
            (.left, (2, 20), (2, 60)), (.right, (117, 60), (117, 20)),
            (.top, (30, 78), (90, 78)), (.bottom, (90, 2), (30, 2)),
        ]
        for (expected, from, to) in cases {
            var r = EdgeRecognizer()
            let events = slide(&r, line(from, to))
            XCTAssertEqual(edge(events), expected)
            XCTAssertEqual(events.last, .ended(expected, cancelled: false))
            XCTAssertFalse(r.isActive)
        }
    }

    func testDeltasAddUpToTheTravelAfterActivation() {
        var r = EdgeRecognizer()
        let events = slide(&r, line((117, 20), (117, 60), 40))
        let total = events.reduce(0.0) { sum, e in
            if case .moved(_, let delta, _) = e { return sum + delta }
            return sum
        }
        XCTAssertEqual(total, 38, accuracy: 0.001)
    }

    func testPointingFromTheMiddleOntoAnEdgeIsIgnored() {
        var r = EdgeRecognizer()
        XCTAssertTrue(slide(&r, line((60, 40), (118, 40)) + line((118, 40), (118, 70))).isEmpty)
    }

    func testMovingInwardsFromAnEdgeIsPointing() {
        var r = EdgeRecognizer()
        XCTAssertNil(edge(slide(&r, line((2, 40), (60, 42)))))
    }

    func testCornerFollowsTheDirectionOfTravel() {
        var a = EdgeRecognizer(), b = EdgeRecognizer()
        XCTAssertEqual(edge(slide(&a, line((117, 2), (117, 50)))), .right)
        XCTAssertEqual(edge(slide(&b, line((117, 2), (60, 2)))), .bottom)
    }

    func testRestingThumbNeverStartsASlide() {
        var r = EdgeRecognizer()
        let rest = Array(repeating: (60.0, 2.0), count: 200) // 1.6 s
        XCTAssertNil(edge(slide(&r, rest + line((60, 2), (100, 2)))))
    }

    func testTwoFingersAreLeftToTheSystem() {
        var r = EdgeRecognizer()
        for i in 0..<20 {
            let y = 20 + Double(i) * 2
            let e = r.process([Touch(id: 1, x: 117, y: y), Touch(id: 2, x: 100, y: y)], pad: pad, time: Double(i) * 0.008)
            XCTAssertNil(e)
        }
        // Lifting one finger must not turn the other one into a slide.
        XCTAssertNil(r.process([Touch(id: 1, x: 117, y: 62)], pad: pad, time: 0.2))
        XCTAssertNil(r.process([Touch(id: 1, x: 117, y: 75)], pad: pad, time: 0.21))
    }

    func testSecondFingerDoesNotInterruptARunningSlide() {
        var r = EdgeRecognizer()
        _ = slide(&r, line((117, 20), (117, 40)), lift: false)
        let e = r.process([Touch(id: 1, x: 117, y: 42), Touch(id: 2, x: 50, y: 40)], pad: pad, time: 1)
        guard case .moved(.right, let delta, _) = e else { return XCTFail("\(String(describing: e))") }
        XCTAssertEqual(delta, 2, accuracy: 0.001)
    }

    func testPalmIsNotAFinger() {
        var r = EdgeRecognizer()
        for i in 0..<20 {
            let t = Touch(id: 1, x: 3, y: 20 + Double(i) * 2, diameter: 28)
            XCTAssertNil(r.process([t], pad: pad, time: Double(i) * 0.008))
        }
    }

    func testBlockedWhileTyping() {
        var r = EdgeRecognizer()
        XCTAssertTrue(slide(&r, line((117, 20), (117, 60)), blocked: true).isEmpty)
    }

    func testDisabledEdgeDoesNothing() {
        var config = EdgeRecognizer.Config()
        config.edges = [.left]
        var r = EdgeRecognizer(config: config)
        XCTAssertTrue(slide(&r, line((117, 20), (117, 60))).isEmpty)
    }

    func testResetCancelsARunningSlide() {
        var r = EdgeRecognizer()
        _ = slide(&r, line((2, 20), (2, 60)), lift: false)
        XCTAssertEqual(r.reset(), .ended(.left, cancelled: true))
        XCTAssertNil(r.reset())
    }

    // MARK: Corners

    private func cornerRecognizer(_ corners: Set<PadCorner> = [.topLeft]) -> EdgeRecognizer {
        var config = EdgeRecognizer.Config()
        config.corners = corners
        return EdgeRecognizer(config: config)
    }

    private func rest(_ x: Double, _ y: Double, frames: Int) -> [(Double, Double)] {
        Array(repeating: (x, y), count: frames)
    }

    func testTapInEveryCorner() {
        let cases: [(PadCorner, Double, Double)] = [
            (.topLeft, 7, 73), (.topRight, 112, 73), (.bottomLeft, 7, 7), (.bottomRight, 112, 7),
        ]
        for (corner, x, y) in cases {
            var r = cornerRecognizer(Set(PadCorner.allCases))
            XCTAssertEqual(slide(&r, rest(x, y, frames: 12)), [.landed, .tapped(corner)])
            XCTAssertFalse(r.isInCorner)
        }
    }

    func testCornersAreOffUntilChosen() {
        var r = EdgeRecognizer(), other = cornerRecognizer([.topRight])
        XCTAssertEqual(slide(&r, rest(2, 78, frames: 12)), [.landed])
        XCTAssertEqual(slide(&other, rest(7, 73, frames: 12)), [])
    }

    func testSlideFromACornerIsNotATap() {
        var r = cornerRecognizer()
        let events = slide(&r, line((2, 78), (2, 30)))
        XCTAssertEqual(edge(events), .left)
        XCTAssertFalse(events.contains(.tapped(.topLeft)))
    }

    func testPointingFromACornerIsNotATap() {
        var r = cornerRecognizer()
        XCTAssertEqual(slide(&r, line((8, 72), (50, 40)), lift: false), [.landed])
        XCTAssertFalse(r.isInCorner)
        XCTAssertNil(r.process([], pad: pad, time: 1))
    }

    func testRestingOrBrushingACornerIsNotATap() {
        var long = cornerRecognizer(), short = cornerRecognizer()
        XCTAssertEqual(slide(&long, rest(7, 73, frames: 100)), [.landed]) // 0.8 s
        XCTAssertEqual(slide(&short, rest(7, 73, frames: 1)), [.landed])
    }

    func testTapWithASecondFingerOrWhileTypingIsIgnored() {
        var r = cornerRecognizer(), typing = cornerRecognizer()
        _ = slide(&r, rest(7, 73, frames: 5), lift: false)
        XCTAssertNil(r.process([Touch(id: 1, x: 7, y: 73), Touch(id: 2, x: 60, y: 40)], pad: pad, time: 0.05))
        XCTAssertNil(r.process([], pad: pad, time: 0.1))
        XCTAssertEqual(slide(&typing, rest(7, 73, frames: 12), blocked: true), [])
    }

    // MARK: Corners that wait for a press

    /// Feeds frames of one or more fingers; the trackpad is pressed from the given frame on.
    private func press(
        _ corners: Set<PadCorner>, from frame: Int?, frames: Int = 40, _ touches: (Int) -> [Touch]
    ) -> [EdgeRecognizer.Event] {
        var r = cornerRecognizer(corners)
        r.config.cornersNeedPress = true
        var events: [EdgeRecognizer.Event] = []
        for i in 0..<frames {
            let isDown = frame.map { i >= $0 } ?? false
            r.process(touches(i), pad: pad, time: Double(i) * 0.008, isBlocked: { isDown }, isPressed: { isDown }).map { events.append($0) }
        }
        r.process([], pad: pad, time: Double(frames) * 0.008).map { events.append($0) }
        XCTAssertFalse(r.isInCorner)
        return events
    }

    func testPressReactsAtOnceAndOnlyOnce() {
        XCTAssertEqual(press([.topLeft], from: 10) { _ in [Touch(id: 1, x: 7, y: 73)] }, [.landed, .tapped(.topLeft)])
        XCTAssertEqual(press([.topLeft], from: nil) { _ in [Touch(id: 1, x: 7, y: 73)] }, [.landed])
        // Resting first is fine, however long.
        XCTAssertEqual(press([.topLeft], from: 400, frames: 420) { _ in [Touch(id: 1, x: 7, y: 73)] }, [.landed, .tapped(.topLeft)])
    }

    func testRollingAndFlatteningFingerStillPressesTheCorner() {
        // Drifts 5 mm along the volume edge and grows past the size of a palm.
        let events = press([.topRight], from: 30) { i in
            [Touch(id: 1, x: 115, y: 74 - Double(min(i, 30)) / 6, diameter: 9 + Double(i) * 0.4)]
        }
        XCTAssertEqual(events, [.landed, .tapped(.topRight)])
    }

    func testThumbMayRestDuringAPressInATopCorner() {
        let thumb = Touch(id: 1, x: 45, y: 8, diameter: 14)
        func events(_ corner: PadCorner, _ x: Double, _ y: Double, thumbFirst: Bool) -> [EdgeRecognizer.Event] {
            press([corner], from: 25) { i in
                let finger = Touch(id: 2, x: x, y: y)
                if i < 10 { return [thumbFirst ? thumb : finger] }
                return [thumb, finger]
            }
        }
        XCTAssertEqual(events(.topLeft, 7, 73, thumbFirst: true), [.landed, .tapped(.topLeft)].suffix(2))
        XCTAssertEqual(events(.topLeft, 7, 73, thumbFirst: false), [.landed, .tapped(.topLeft)])
        // Also when the thumb rests on the bottom edge.
        XCTAssertTrue(press([.topLeft], from: 25) { i in
            let edge = Touch(id: 1, x: 45, y: 2), finger = Touch(id: 2, x: 7, y: 73)
            return i < 10 ? [edge] : [edge, finger]
        }.contains(.tapped(.topLeft)))
        // A thumb that clicks in the bottom corner while the other finger points stays a click.
        XCTAssertFalse(events(.bottomLeft, 7, 7, thumbFirst: true).contains(.tapped(.bottomLeft)))
    }

    func testTwoFingersTogetherAreNotACornerPress() {
        let events = press([.topLeft], from: 10) { _ in [Touch(id: 1, x: 7, y: 73), Touch(id: 2, x: 24, y: 70)] }
        XCTAssertEqual(events, [])
    }

    func testSlideFromAPressCornerStillWorks() {
        let events = press([.topRight], from: nil) { i in [Touch(id: 1, x: 116, y: 76 - Double(i))] }
        XCTAssertEqual(edge(events), .right)
        XCTAssertFalse(events.contains(.tapped(.topRight)))
    }

    func testPointingAcrossTheCornerAndClickingIsNotACornerPress() {
        let events = press([.topLeft], from: 35) { i in [Touch(id: 1, x: 60 - Double(min(i, 30)) * 1.8, y: 73)] }
        XCTAssertEqual(events, [])
    }

    func testTapNextToARestingPalmIsIgnored() {
        var r = cornerRecognizer()
        let palm = Touch(id: 2, x: 60, y: 10, diameter: 28)
        for i in 0..<12 {
            _ = r.process([Touch(id: 1, x: 7, y: 73), palm], pad: pad, time: Double(i) * 0.008)
        }
        XCTAssertNil(r.process([palm], pad: pad, time: 0.1))
    }
}
