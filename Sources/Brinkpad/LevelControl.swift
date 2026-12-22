import Foundation

/// Something with a 0...1 level that an edge can control.
protocol LevelControl {
    /// nil when it can't be controlled right now.
    func read() -> Double?
    func write(_ level: Double)
}
