import Foundation
import IOKit.pwr_mgt

/// Stops the display and the Mac from sleeping until it is turned off or the app quits.
@MainActor
final class KeepAwake {
    static let shared = KeepAwake()
    private var assertion: IOPMAssertionID?
    var onChange: ((Bool) -> Void)?

    var isOn: Bool { assertion != nil }

    func toggle() {
        if let assertion {
            IOPMAssertionRelease(assertion)
            self.assertion = nil
        } else {
            var id = IOPMAssertionID(0)
            let result = IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn), "Brinkpad keeps this Mac awake" as CFString, &id)
            if result == kIOReturnSuccess { assertion = id }
        }
        onChange?(isOn)
    }
}
