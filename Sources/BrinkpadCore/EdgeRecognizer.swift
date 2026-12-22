import Foundation

/// Turns raw touch frames into edge slides and corner taps.
///
/// A slide has to start with a single finger landing inside an edge strip and
/// then travelling along that edge. Anything else (pointing, scrolling, a thumb
/// resting on the pad, a palm) is left alone until every finger has lifted.
/// A finger that lands in a corner and lifts again without moving is a tap.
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
        public var cornerSize = 10.0
        /// A tap lasts at least this long, which leaves out stray contacts...
        public var minimumTapTime = 0.02
        /// ...and at most this long. A press may take longer.
        public var tapTimeout = 0.5
        public var pressTimeout = 1.0
        /// Contacts larger than this are palms.
        public var palmDiameter = 20.0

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
        /// Not ours. Wait until the trackpad is empty.
        case ignoring
    }

    public var config: Config
    private var state = State.idle
    /// The trackpad was pressed since the finger landed.
    private var wasPressed = false

    public init(config: Config = Config()) {
        self.config = config
    }

    public var isActive: Bool {
        if case .active = state { return true }
        return false
    }

    /// A finger is in a corner and may still turn out to be a tap.
    public var isCornerPending: Bool {
        if case .candidate(_, .some, _, _) = state { return true }
        return false
    }

    /// Drops the current gesture, for example when the trackpad disconnects.
    public mutating func reset() -> Event? {
        defer { state = .idle }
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

        switch state {
        case .idle:
            guard !touches.isEmpty else { return nil }
            guard touches.count == 1, let touch = touches.first else {
                state = .ignoring
                return nil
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
            wasPressed = false
            return .landed

        case .candidate(let edges, let corner, let start, let startTime):
            guard !touches.isEmpty else {
                // A palm that is still there means this wasn't a deliberate tap.
                state = all.isEmpty ? .idle : .ignoring
                guard let corner, all.isEmpty,
                      (config.minimumTapTime...cornerTimeout).contains(time - startTime),
                      wasPressed || !config.cornersNeedPress
                else { return nil }
                return .tapped(corner)
            }
            guard touches.count == 1, let touch = touches.first, touch.id == start.id,
                  time - startTime <= config.restTimeout
            else {
                state = .ignoring
                return nil
            }
            if corner != nil, config.cornersNeedPress, !wasPressed { wasPressed = isPressed() }
            let dx = abs(touch.x - start.x), dy = abs(touch.y - start.y)
            guard max(dx, dy) >= config.activationDistance else {
                if corner != nil, time - startTime > cornerTimeout {
                    state = .candidate(edges: edges, corner: nil, start: start, time: startTime)
                }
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

        case .ignoring:
            if all.isEmpty { state = .idle }
            return nil
        }
    }

    private var cornerTimeout: Double { config.cornersNeedPress ? config.pressTimeout : config.tapTimeout }

    private func position(of touch: Touch, _ edge: PadEdge, _ pad: PadSize) -> Position {
        let fraction = pad.along(touch, edge) / pad.length(of: edge)
        return Position(fraction: min(max(fraction, 0), 1), inset: pad.inset(of: touch, from: edge))
    }
}
