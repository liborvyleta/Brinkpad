import CoreGraphics
import Foundation

/// The built-in display and Apple's own external displays.
struct BrightnessControl: LevelControl {
    private typealias CanChange = @convention(c) (CGDirectDisplayID) -> Bool
    private typealias Get = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Set = @convention(c) (CGDirectDisplayID, Float) -> Int32

    private let canChange: CanChange?
    private let get: Get?
    private let set: Set?

    init() {
        let framework = PrivateFramework("DisplayServices")
        canChange = framework.function("DisplayServicesCanChangeBrightness")
        get = framework.function("DisplayServicesGetBrightness")
        set = framework.function("DisplayServicesSetBrightness")
    }

    /// The display under the pointer when it supports it, otherwise any that does.
    private var display: CGDirectDisplayID? {
        guard let canChange else { return nil }
        var ids = [CGDirectDisplayID](repeating: 0, count: 8)
        var count: UInt32 = 0
        if let point = CGEvent(source: nil)?.location,
           CGGetDisplaysWithPoint(point, 1, &ids, &count) == .success, count > 0, canChange(ids[0]) {
            return ids[0]
        }
        guard CGGetActiveDisplayList(8, &ids, &count) == .success else { return nil }
        return ids.prefix(Int(count)).first { canChange($0) }
    }

    func read() -> Double? {
        guard let display, let get else { return nil }
        var value: Float = 0
        return get(display, &value) == 0 ? Double(value) : nil
    }

    func write(_ level: Double) {
        guard let display, let set else { return }
        _ = set(display, Float(level))
    }
}
