import Foundation

/// Apple's private frameworks are opened at runtime, so a function that
/// disappears in a future macOS disables one feature instead of the whole app.
struct PrivateFramework {
    private let handle: UnsafeMutableRawPointer?

    init(_ name: String) {
        handle = dlopen("/System/Library/PrivateFrameworks/\(name).framework/\(name)", RTLD_NOW)
    }

    var isLoaded: Bool { handle != nil }

    func function<T>(_ name: String, as type: T.Type = T.self) -> T? {
        guard let handle, let symbol = dlsym(handle, name) else { return nil }
        return unsafeBitCast(symbol, to: T.self)
    }
}
