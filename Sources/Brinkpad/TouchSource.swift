import BrinkpadCore
import CMultitouch
import Foundation
import IOKit

/// Reads finger positions from every connected trackpad.
///
/// Frames arrive on a private thread, and only while something touches a
/// trackpad, so the app is completely idle the rest of the time.
final class TouchSource {
    typealias Handler = (_ device: UInt, _ touches: [Touch], _ pad: PadSize, _ time: Double) -> Void

    private typealias Register = @convention(c) (BPDeviceRef, BPFrameCallback) -> Void
    private typealias Start = @convention(c) (BPDeviceRef, Int32) -> Int32
    private typealias Stop = @convention(c) (BPDeviceRef) -> Int32
    private typealias Dimensions = @convention(c) (
        BPDeviceRef, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>) -> Int32
    private typealias CreateList = @convention(c) () -> Unmanaged<CFArray>?

    private let framework = PrivateFramework("MultitouchSupport")
    private var devices: CFArray?
    private var notificationPort: IONotificationPortRef?
    private var iterator: io_iterator_t = 0

    // The C callback carries no context, so the state it needs is global.
    private static let lock = NSLock()
    private static var handler: Handler?
    private static var pads: [UInt: PadSize] = [:]

    /// Called on the main thread when trackpads were stopped and started again.
    var onRestart: (() -> Void)?

    var deviceCount: Int { devices.map(CFArrayGetCount) ?? 0 }

    init(handler: @escaping Handler) {
        Self.lock.withLock { Self.handler = handler }
    }

    func start() {
        connect()
        watchForNewDevices()
    }

    /// Needed after sleep and whenever a Magic Trackpad comes or goes.
    func restart() {
        disconnect()
        connect()
        onRestart?()
    }

    private func connect() {
        guard let createList: CreateList = framework.function("MTDeviceCreateList"),
              let register: Register = framework.function("MTRegisterContactFrameCallback"),
              let start: Start = framework.function("MTDeviceStart"),
              let list = createList()?.takeRetainedValue()
        else { return }
        let dimensions: Dimensions? = framework.function("MTDeviceGetSensorSurfaceDimensions")

        devices = list
        forEachDevice(in: list) { device in
            var width: Int32 = 0, height: Int32 = 0
            _ = dimensions?(device, &width, &height)
            // Reported in hundredths of a millimetre. Fall back to a 13-inch MacBook.
            let pad = width > 0 && height > 0
                ? PadSize(width: Double(width) / 100, height: Double(height) / 100)
                : PadSize(width: 119, height: 80)
            Self.lock.withLock { Self.pads[UInt(bitPattern: device)] = pad }
            register(device, Self.callback)
            _ = start(device, 0)
        }
    }

    private func disconnect() {
        guard let list = devices else { return }
        let unregister: Register? = framework.function("MTUnregisterContactFrameCallback")
        let stop: Stop? = framework.function("MTDeviceStop")
        forEachDevice(in: list) { device in
            unregister?(device, Self.callback)
            _ = stop?(device)
        }
        Self.lock.withLock { Self.pads.removeAll() }
        devices = nil
        // A last frame may still be in flight on the private thread.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { withExtendedLifetime(list) {} }
    }

    private func forEachDevice(in list: CFArray, _ body: (BPDeviceRef) -> Void) {
        for i in 0..<CFArrayGetCount(list) {
            if let raw = CFArrayGetValueAtIndex(list, i) { body(BPDeviceRef(mutating: raw)) }
        }
    }

    private static let callback: BPFrameCallback = { device, contacts, count, time, _ in
        guard let device else { return }
        let key = UInt(bitPattern: device)
        TouchSource.lock.lock()
        let pad = TouchSource.pads[key]
        let handler = TouchSource.handler
        TouchSource.lock.unlock()
        guard let pad, let handler else { return }

        var touches: [Touch] = []
        if let contacts {
            for i in 0..<Int(count) {
                let c = contacts[i]
                guard c.state == 4 || c.state == 5 else { continue }
                touches.append(Touch(
                    id: Int(c.identifier),
                    x: Double(c.normalized.position.x) * pad.width,
                    y: Double(c.normalized.position.y) * pad.height,
                    diameter: Double(c.majorAxis)))
            }
        }
        handler(key, touches, pad, time)
    }

    // MARK: Hot plugging

    private func watchForNewDevices() {
        guard let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        notificationPort = port
        IONotificationPortSetDispatchQueue(port, .main)
        let result = IOServiceAddMatchingNotification(
            port, kIOFirstMatchNotification, IOServiceMatching("AppleMultitouchDevice"),
            { context, iterator in
                TouchSource.drain(iterator)
                guard let context else { return }
                let source = Unmanaged<TouchSource>.fromOpaque(context).takeUnretainedValue()
                // Give the new device a moment to become usable.
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { source.restart() }
            },
            Unmanaged.passUnretained(self).toOpaque(), &iterator)
        if result == KERN_SUCCESS { Self.drain(iterator) } // arms the notification
    }

    private static func drain(_ iterator: io_iterator_t) {
        while case let service = IOIteratorNext(iterator), service != 0 { IOObjectRelease(service) }
    }
}
