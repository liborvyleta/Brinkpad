import Foundation

/// Sets levels away from the main thread. When the system can't keep up, only
/// the newest value is written, so the level never trails behind the finger.
final class LevelWriter: @unchecked Sendable {
    private let queue = DispatchQueue(label: "brinkpad.levels", qos: .userInteractive)
    private let lock = NSLock()
    private var pending: (LevelControl, Double)?

    func write(_ level: Double, to control: LevelControl) {
        let isIdle = lock.withLock {
            defer { pending = (control, level) }
            return pending == nil
        }
        guard isIdle else { return }
        queue.async { [self] in
            let next = lock.withLock {
                defer { pending = nil }
                return pending
            }
            if let (control, level) = next { control.write(level) }
        }
    }

    /// Waits until everything is written.
    func flush() { queue.sync {} }
}
