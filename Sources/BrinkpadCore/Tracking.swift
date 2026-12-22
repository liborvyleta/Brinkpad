import Foundation

/// Follows a finger and turns millimetres into a 0...1 level.
public struct LevelTracker: Sendable {
    public enum Tick: Equatable, Sendable { case none, step, limit }

    /// Travel that covers the whole range at normal sensitivity.
    public static let fullTravel = 60.0
    /// The segments of the macOS indicator, one per press of a volume key.
    public static let segments = 16.0

    /// The level to set and show.
    public private(set) var level: Double
    /// Where the finger is, between steps.
    private var position: Double

    public init(level: Double) {
        self.level = min(max(level, 0), 1)
        position = self.level
    }

    /// The position is clamped as it goes, so turning back at the end of the
    /// range responds immediately.
    /// - Parameter steps: number of equal steps in the range, or nil to move smoothly.
    public mutating func move(by millimetres: Double, sensitivity: Double, steps: Double?) -> Tick {
        let old = level
        position = min(max(position + millimetres * sensitivity / Self.fullTravel, 0), 1)
        if let steps {
            // A level between two steps stays put until the finger reaches another one.
            let step = (position * steps).rounded()
            if step != (level * steps).rounded() { level = step / steps }
        } else {
            level = position
        }
        guard level != old else { return .none }
        if level == 0 || level == 1 { return .limit }
        if steps != nil { return .step }
        return Int(old * Self.segments) != Int(level * Self.segments) ? .step : .none
    }
}

/// Maps a position on the bottom edge to an item in the strip.
///
/// The mapping is absolute, so an item always lives at the same place on the
/// trackpad and can be learned by feel.
public struct StripSelector: Sendable {
    public let count: Int
    public private(set) var index: Int
    /// Part of the edge left unused on each side, so the outer items are easy to reach.
    private let margin = 0.08
    /// How far past a boundary the finger must go, as a share of one item.
    private let hysteresis = 0.15

    public init?(count: Int, fraction: Double) {
        guard count > 0 else { return nil }
        self.count = count
        self.index = 0
        self.index = Self.clamp(Int(slot(fraction).rounded(.down)), count)
    }

    /// Returns true when the selection changed.
    public mutating func move(to fraction: Double) -> Bool {
        let slot = slot(fraction)
        guard slot < Double(index) - hysteresis || slot > Double(index + 1) + hysteresis else {
            return false
        }
        let new = Self.clamp(Int(slot.rounded(.down)), count)
        defer { index = new }
        return new != index
    }

    private func slot(_ fraction: Double) -> Double {
        (fraction - margin) / (1 - 2 * margin) * Double(count)
    }

    private static func clamp(_ value: Int, _ count: Int) -> Int {
        min(max(value, 0), count - 1)
    }
}
