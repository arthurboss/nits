import CoreGraphics
import Darwin

/// `CGDisplayIsVirtualDevice` is present in the shared cache and listed by the
/// SDK's text-based stub, but not linkable on this toolchain, so resolve it at
/// runtime. The symbol is also absent on recent macOS builds, so callers combine
/// this with the zero-identity heuristic below.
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

    public static func isVirtual(_ displayID: CGDirectDisplayID) -> Bool {
        if isVirtualSymbolValue(displayID) != 0 { return true }
        // Virtual and phantom displays report no vendor/model, and CoreGraphics
        // leaves both at zero. Fail closed: such a display must never justify
        // turning off the built-in panel.
        return CGDisplayVendorNumber(displayID) == 0 && CGDisplayModelNumber(displayID) == 0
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
