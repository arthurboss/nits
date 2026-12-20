import CoreGraphics
import Darwin
import Foundation
import os

/// Runtime-resolved SkyLight calls that enable or disable a physical display.
///
/// These symbols are private: on Apple Silicon `SLSConfigureDisplayEnabled` performs
/// a real disconnect (the display leaves `CGGetOnlineDisplayList`), while
/// `SLSGetDisplayList` keeps listing it so it can be found again. Every call is
/// capability-checked; a missing symbol degrades to `CGError.failure` instead of
/// crashing.
public final class SkyLightDisplayEnabled: @unchecked Sendable {
    public typealias ConfigureEnabledFunction =
        @convention(c) (CGDisplayConfigRef, CGDirectDisplayID, Bool) -> CGError
    public typealias GetDisplayListFunction =
        @convention(c) (UInt32, UnsafeMutablePointer<CGDirectDisplayID>?, UnsafeMutablePointer<UInt32>?) -> CGError

    public static let shared = SkyLightDisplayEnabled()

    private static let frameworkPath =
        "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight"

    private let configureEnabledFunction: ConfigureEnabledFunction?
    private let getDisplayListFunction: GetDisplayListFunction?
    public let isAvailable: Bool

    private init() {
        // Keep the handles open for the process lifetime; the function pointers are
        // only valid while the images are loaded.
        let skyLightHandle = dlopen(Self.frameworkPath, RTLD_LAZY | RTLD_LOCAL)
        let globalHandle = dlopen(nil, RTLD_LAZY)

        func resolve(_ name: String) -> UnsafeMutableRawPointer? {
            if let skyLightHandle, let symbol = dlsym(skyLightHandle, name) {
                return symbol
            }
            if let globalHandle, let symbol = dlsym(globalHandle, name) {
                return symbol
            }
            return nil
        }

        configureEnabledFunction = resolve("SLSConfigureDisplayEnabled").map {
            unsafeBitCast($0, to: ConfigureEnabledFunction.self)
        }
        getDisplayListFunction = resolve("SLSGetDisplayList").map {
            unsafeBitCast($0, to: GetDisplayListFunction.self)
        }
        isAvailable = configureEnabledFunction != nil && getDisplayListFunction != nil

        if !isAvailable {
            Logger(subsystem: "com.arthurboss.nits", category: "display")
                .notice("SkyLight display enable symbols unavailable; built-in display toggle disabled")
        }
    }

    /// Must be called inside a `CGBeginDisplayConfiguration` transaction.
    public func setEnabled(
        _ enabled: Bool,
        displayID: CGDirectDisplayID,
        config: CGDisplayConfigRef
    ) -> CGError {
        guard let configureEnabledFunction else { return .failure }
        return configureEnabledFunction(config, displayID, enabled)
    }

    /// Every display the WindowServer knows about, including SkyLight-disabled ones
    /// that `CGGetOnlineDisplayList` omits.
    public func allDisplayIDs() -> [CGDirectDisplayID] {
        guard let getDisplayListFunction else { return [] }
        var count: UInt32 = 0
        guard getDisplayListFunction(0, nil, &count) == .success, count > 0 else {
            return []
        }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard getDisplayListFunction(count, &ids, &count) == .success else {
            return []
        }
        return Array(ids.prefix(Int(count)))
    }
}
