import Foundation

final class KeyboardLightControl: LevelControl {
    private typealias Get = @convention(c) (AnyObject, Selector, UInt64) -> Float
    private typealias Set = @convention(c) (AnyObject, Selector, Float, UInt64) -> Bool

    private static let getSelector = NSSelectorFromString("brightnessForKeyboard:")
    private static let setSelector = NSSelectorFromString("setBrightness:forKeyboard:")
    private static let listSelector = NSSelectorFromString("copyKeyboardBacklightIDs")

    private let client: NSObject?
    private let get: Get?
    private let set: Set?

    init() {
        let framework = PrivateFramework("CoreBrightness")
        guard framework.isLoaded,
              let type = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type,
              type.instancesRespond(to: Self.getSelector),
              type.instancesRespond(to: Self.setSelector),
              type.instancesRespond(to: Self.listSelector)
        else {
            client = nil
            get = nil
            set = nil
            return
        }
        let object = type.init()
        client = object
        get = unsafeBitCast(object.method(for: Self.getSelector), to: Get.self)
        set = unsafeBitCast(object.method(for: Self.setSelector), to: Set.self)
    }

    private var keyboard: UInt64? {
        let ids = client?.perform(Self.listSelector)?.takeRetainedValue() as? [NSNumber]
        return ids?.first?.uint64Value
    }

    func read() -> Double? {
        guard let client, let get, let keyboard else { return nil }
        return Double(get(client, Self.getSelector, keyboard))
    }

    func write(_ level: Double) {
        guard let client, let set, let keyboard else { return }
        _ = set(client, Self.setSelector, Float(level), keyboard)
    }
}
