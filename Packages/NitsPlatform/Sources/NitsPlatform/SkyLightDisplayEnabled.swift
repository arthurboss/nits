import CoreGraphics
import Darwin
import Foundation

/// Physical display enable/disable through SkyLight.
///
/// On Apple Silicon this is a real disconnect: a disabled display drops out of
/// `CGGetOnlineDisplayList`. `SLSGetDisplayList` still lists it, which is how a
/// later phase re-finds a display to reconnect. Both calls run inside a
/// `CGBeginDisplayConfiguration` transaction; the config token, not a
/// connection ID, is the first argument.
public enum SkyLightDisplayEnabled {
    public static var isAvailable: Bool {
        setEnabledFunction != nil
    }

    /// Every attached display, including ones disabled through this API.
    public static func displayList() -> [CGDirectDisplayID] {
        guard let listFunction else { return [] }
        var count: UInt32 = 0
        guard listFunction(0, nil, &count) == .success, count > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard listFunction(count, &ids, &count) == .success else { return [] }
        return Array(ids.prefix(Int(count)))
    }

    /// Enables or disables one display inside an existing configuration
    /// transaction. Returns `nil` when the private symbol is unavailable.
    public static func setEnabled(
        _ enabled: Bool,
        for displayID: CGDirectDisplayID,
        config: CGDisplayConfigRef
    ) -> CGError? {
        setEnabledFunction?(config, displayID, enabled)
    }

    private typealias SetEnabledFunction = @convention(c) (
        CGDisplayConfigRef,
        CGDirectDisplayID,
        Bool
    ) -> CGError

    private typealias DisplayListFunction = @convention(c) (
        UInt32,
        UnsafeMutablePointer<CGDirectDisplayID>?,
        UnsafeMutablePointer<UInt32>
    ) -> CGError

    private static let setEnabledFunction: SetEnabledFunction? = SkyLightLibrary.function([
        "SLSConfigureDisplayEnabled",
        "CGSConfigureDisplayEnabled"
    ])

    private static let listFunction: DisplayListFunction? = SkyLightLibrary.function([
        "SLSGetDisplayList",
        "CGSGetDisplayList"
    ])
}
