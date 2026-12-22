import ServiceManagement

enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    /// Returns the state after the change, which macOS may refuse.
    @discardableResult
    static func set(_ on: Bool) -> Bool {
        guard on != isOn else { return isOn }
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("Brinkpad: login item: %@", error.localizedDescription)
        }
        return isOn
    }
}
