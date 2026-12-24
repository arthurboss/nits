import CoreGraphics
import Darwin

/// `CGDisplayIsVirtualDevice` is present in the shared cache and listed by the
/// SDK's text-based stub, but not linkable on this toolchain, so resolve it at
/// runtime. The symbol is absent on recent macOS builds; `CoreDisplayInfo`
/// reads the same flag from the per-display info dictionary as a fallback.
private let virtualDisplaySymbol: (@convention(c) (CGDirectDisplayID) -> UInt32)? = {
    guard let handle = dlopen(
        "/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics",
        RTLD_LAZY
    ), let symbol = dlsym(handle, "CGDisplayIsVirtualDevice") else {
        return nil
    }
    return unsafeBitCast(symbol, to: (@convention(c) (CGDirectDisplayID) -> UInt32).self)
}()

public enum DisplayTopology {
    /// Gamma transfer tables are ignored on virtual, AirPlay, and DisplayLink
    /// style displays, so those need the overlay fallback.
    public static func supportsGammaDimming(_ displayID: CGDirectDisplayID) -> Bool {
        !isVirtual(displayID) && CGDisplayIsInHWMirrorSet(displayID) == 0
    }

    /// A display that only exists in the compositor: BetterDisplay-style virtual
    /// screens, Sidecar, AirPlay, and SkyLight phantoms. Zero vendor/model alone
    /// is not proof: real panels behind a KVM or capture adapter can report no
    /// EDID identity while still driving a physical external display engine.
    public static func isVirtual(_ displayID: CGDirectDisplayID) -> Bool {
        if isVirtualSymbolValue(displayID) != 0 { return true }
        return CoreDisplayInfo.isVirtualDevice(for: displayID)
            || CoreDisplayInfo.isAirPlay(for: displayID)
    }

    public static func isAppleDisplay(_ displayID: CGDirectDisplayID) -> Bool {
        CGDisplayVendorNumber(displayID) == DisplayServicesAPI.appleVendorID
            || CGDisplayIsBuiltin(displayID) != 0
    }

    private static func isVirtualSymbolValue(_ displayID: CGDirectDisplayID) -> UInt32 {
        guard let virtualDisplaySymbol else { return 0 }
        return virtualDisplaySymbol(displayID)
    }
}
