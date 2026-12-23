import Foundation

/// The blur that macOS puts behind you in any app, the same as Portrait in the
/// Video menu of the menu bar. Needs Apple silicon.
@MainActor
enum BackgroundBlur {
    private typealias Ask = @convention(c) (NSString, NSString) -> Bool
    private typealias Set = @convention(c) (NSString, Bool, NSString) -> Bool

    private static let framework = PrivateFramework("AVFCapture")
    private static let isSupported: Ask? = framework.function("AVControlCenterVideoEffectsModuleIsEffectSupportedForBundleID")
    private static let isEnabled: Ask? = framework.function("AVControlCenterVideoEffectsModuleIsEffectEnabledForBundleID")
    private static let setEnabled: Set? = framework.function("AVControlCenterVideoEffectsModuleSetEffectEnabledForBundleID")
    private static let effect: NSString = "AVControlCenterVideoEffectBackgroundBlur"

    /// - Returns: the new state, or nil when this Mac or its camera can't blur.
    static func toggle(for bundleID: String) -> Bool? {
        guard let isSupported, let isEnabled, let setEnabled, isSupported(effect, bundleID as NSString) else { return nil }
        let wanted = !isEnabled(effect, bundleID as NSString)
        // macOS remembers the blur for each app, and some apps leave the camera to a helper.
        for id in [bundleID, "\(bundleID).modulehost", "\(bundleID).helper"] { _ = setEnabled(effect, wanted, id as NSString) }
        return isEnabled(effect, bundleID as NSString) == wanted ? wanted : nil
    }
}
