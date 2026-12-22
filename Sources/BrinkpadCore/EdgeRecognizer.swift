import Foundation

/// Turns raw touch frames into edge slides and corner taps.
///
/// A slide has to start with a single finger landing inside an edge strip and
/// then travelling along that edge. Anything else (pointing, scrolling, a thumb
/// resting on the pad, a palm) is left alone until every finger has lifted.
/// A corner reacts to a light tap or, when it waits for a press, at the moment of the press.
public struct EdgeRecognizer: Sendable {
    public struct Config: Equatable, Sendable {
        /// Edges that currently do something.
        public var edges: Set<PadEdge> = Set(PadEdge.allCases)
        /// Corners that react to a tap.
        public var corners: Set<PadCorner> = []
        /// Width of the strips in millimetres.
        public var edgeWidth = 5.0
        /// Travel along the edge before a slide begins.
        public var activationDistance = 2.0
        /// A finger that sits still for longer than this is resting, not sliding.
        public var restTimeout = 1.0
        /// Corners wait for a press instead of a light touch.
        public var cornersNeedPress = false
        /// Side of the square in each corner that takes taps, in millimetres.
        public var cornerSize = 13.0
        /// Fingers roll while they press, so a corner forgives more movement than an edge.
        public var cornerTolerance = 6.0
        /// While a top corner waits for a press, other fingers may rest at least this far away.
        public var restingDistance = 30.0
        /// A tap lasts at least this long, which leaves out stray contacts...
        public var minimumTapTime = 0.02
        /// ...and at most this long. A press may come at any time.
        public var tapTimeout = 0.5
        /// Contacts larger than this are palms.
        public var palmDiameter = 20.0
        /// A finger that presses a corner flattens and may look bigger.
        public var pressDiameter = 30.0

        public init() {}
    }

    public enum Event: Equatable, Sendable {
        /// A finger landed in a strip. It may or may not turn into a slide.
        case landed
        case began(PadEdge, Position)
        case moved(PadEdge, delta: Double, Position)
        case ended(PadEdge, cancelled: Bool)
        case tapped(PadCorner)
    }

    public struct Position: Equatable, Sendable {
        /// 0...1 along the edge.
        public var fraction: Double
        /// Distance from the edge in millimetres.
        public var inset: Double

        public init(fraction: Double, inset: Double) {
            self.fraction = fraction
            self.inset = inset
        }
    }

    private enum State {
        case idle
        case candidate(edges: [PadEdge], corner: PadCorner?, start: Touch, time: Double)
        case active(edge: PadEdge, last: Touch)
        /// The corner has reacted. Wait until its finger lifts.
        case pressed(id: Int)
        /// Not ours. Wait until the trackpad is empty.
        case ignoring
    }

    public var config: Config
    private var state = State.idle
    /// Fingers in the previous frame.
    private var known: Set<Int> = []

    public init(config: Config = Config()) {
        self.config = config
    }

    public var isActive: Bool {
        if case .active = state { return true }
        return false
    }

    /// A finger is in a corner that is about to react or just did.
    public var isInCorner: Bool {
        switch state {
        case .candidate(_, .some, _, _), .pressed: return true
        default: return false
        }
    }

    /// Drops the current gesture, for example when the trackpad disconnects.
    public mutating func reset() -> Event? {
        defer {
            state = .idle
            known = []
        }
        if case .active(let edge, _) = state { return .ended(edge, cancelled: true) }
        return nil
    }

    /// - Parameter isBlocked: true while typing or holding the button. Only
    ///   asked when it matters, never on every frame.
    /// - Parameter isPressed: true while the trackpad is pressed. Asked during corner taps only.
    public mutating func process(
        _ all: [Touch], pad: PadSize, time: Double, isBlocked: () -> Bool = { false },
        isPressed: () -> Bool = { false }
    ) -> Event? {
        let touches = all.filter { $0.diameter < config.palmDiameter }
        defer { known = Set(all.map(\.id)) }

        switch state {
        case .idle:
            guard !touches.isEmpty else { return nil }
            guard touches.count == 1, let touch = touches.first else {
                state = .ignoring
                return landInCorner(all, pad, time, isBlocked)
            }
            // In a corner two edges qualify; the direction of travel decides.
            let edges = PadEdge.allCases.filter {
                config.edges.contains($0) && pad.inset(of: touch, from: $0) <= config.edgeWidth
            }
            let corner = pad.corner(of: touch, size: config.cornerSize).flatMap {
                config.corners.contains($0) ? $0 : nil
            }
            guard !edges.isEmpty || corner != nil, !isBlocked() else {
                state = .ignoring
                return nil
            }
            state = .candidate(edges: edges, corner: corner, start: touch, time: time)
            return .landed

        case .candidate(var edges, var corner, let start, let startTime):
            let age = time - startTime
            guard let touch = all.first(where: { $0.id == start.id }) else {
                // A palm that is still there means this wasn't a deliberate tap.
                state = all.isEmpty ? .idle : .ignoring
                guard let corner, all.isEmpty, !config.cornersNeedPress,
                      (config.minimumTapTime...config.tapTimeout).contains(age)
                else { return nil }
                return .tapped(corner)
            }
            if let inCorner = corner {
                if !allows(others: all, besides: touch, in: inCorner) || touch.diameter >= config.pressDiameter {
                    state = .ignoring
                    return nil
                }
                if config.cornersNeedPress, isPressed() {
                    state = .pressed(id: touch.id)
                    return .tapped(inCorner)
                }
                if !config.cornersNeedPress, age > config.tapTimeout { corner = nil }
            }
            // An edge needs a single finger that doesn't rest.
            if touches.count != 1 || touches.first?.id != touch.id || age > config.restTimeout { edges = [] }
            guard !edges.isEmpty || corner != nil else {
                state = .ignoring
                return landInCorner(all, pad, time, isBlocked)
            }

            let dx = abs(touch.x - start.x), dy = abs(touch.y - start.y)
            guard max(dx, dy) >= (corner == nil ? config.activationDistance : config.cornerTolerance) else {
                state = .candidate(edges: edges, corner: corner, start: start, time: startTime)
                return nil
            }
            let edge = edges.first {
                $0.isVertical ? dy >= 2 * dx : dx >= 2 * dy
            }
            guard let edge, !isBlocked() else {
                state = .ignoring
                return nil
            }
            state = .active(edge: edge, last: touch)
            return .began(edge, position(of: touch, edge, pad))

        case .active(let edge, let last):
            // Extra fingers don't disturb a slide that is already running.
            guard let touch = all.first(where: { $0.id == last.id }) else {
                state = all.isEmpty ? .idle : .ignoring
                return .ended(edge, cancelled: false)
            }
            state = .active(edge: edge, last: touch)
            let delta = pad.along(touch, edge) - pad.along(last, edge)
            return .moved(edge, delta: delta, position(of: touch, edge, pad))

        case .pressed(let id):
            if !all.contains(where: { $0.id == id }) { state = all.isEmpty ? .idle : .ignoring }
            return nil

        case .ignoring:
            guard all.isEmpty else { return landInCorner(all, pad, time, isBlocked) }
            state = .idle
            return nil
        }
    }

    /// Notices a finger that lands in a top corner while others rest, such as the thumb
    /// of the same hand. The bottom corners are left out: there it is the thumb that clicks.
    private mutating func landInCorner(_ all: [Touch], _ pad: PadSize, _ time: Double, _ isBlocked: () -> Bool) -> Event? {
        guard config.cornersNeedPress else { return nil }
        for touch in all where !known.contains(touch.id) {
            guard let corner = pad.corner(of: touch, size: config.cornerSize), config.corners.contains(corner),
                  allows(others: all, besides: touch, in: corner), !isBlocked()
            else { continue }
            state = .candidate(edges: [], corner: corner, start: touch, time: time)
            return .landed
        }
        return nil
    }

    private func allows(others all: [Touch], besides touch: Touch, in corner: PadCorner) -> Bool {
        let others = all.filter { $0.id != touch.id }
        guard config.cornersNeedPress, corner.edges.end == .top else {
            return others.allSatisfy { $0.diameter >= config.palmDiameter }
        }
        return others.allSatisfy { hypot($0.x - touch.x, $0.y - touch.y) >= config.restingDistance }
    }

    private func position(of touch: Touch, _ edge: PadEdge, _ pad: PadSize) -> Position {
        let fraction = pad.along(touch, edge) / pad.length(of: edge)
        return Position(fraction: min(max(fraction, 0), 1), inset: pad.inset(of: touch, from: edge))
    }
}
