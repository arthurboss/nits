import CoreGraphics
import Darwin
import Foundation
import IOKit

/// Read-only access to CoreDisplay's per-display info dictionary and the
/// panel's EDID UUID.
///
/// CoreDisplay exposes `CoreDisplay_DisplayCreateInfoDictionary` from the dyld
/// shared cache on macOS 26+, but does not declare it in the public SDK. The
/// symbol is resolved lazily: when it is unavailable every accessor returns nil
/// and callers keep their existing fallbacks.
enum CoreDisplayInfo {
    private typealias InfoFunction = @convention(c) (CGDirectDisplayID) -> Unmanaged<CFDictionary>?

    /// Monitors spell the alphanumeric panel serial differently across macOS
    /// versions and display families.
    private static let serialStringKeys = [
        "kDisplaySerialString",
        "DisplaySerialString",
        "AlphanumericSerialNumber",
        "DisplayProductSerialNumber",
    ]

    private static let locationKeys = ["kIODisplayLocationKey", "IODisplayLocation"]
    private static let edidUUIDKeys = ["EDID UUID", "IOMFBUUID"]
    private static let virtualValueKeys = ["kCGDisplayIsVirtualDevice", "DisplayIsVirtualDevice"]
    private static let airPlayValueKeys = ["kCGDisplayIsAirPlay", "DisplayIsAirPlay"]
    private static let caDeviceNameKeys = ["CGDisplayCADeviceName"]

    /// The display engine path of a genuine external panel, e.g.
    /// `.../dispext0@A0000000/IOMobileFramebufferShim`. Virtual screens and
    /// SkyLight phantoms have no external display engine behind them.
    private static let externalTransportMarker = "/dispext"
    private static let externalDeviceNamePrefix = "external-"

    private static let infoFunction: InfoFunction? = {
        guard let handle = dlopen(
            "/System/Library/Frameworks/CoreDisplay.framework/CoreDisplay",
            RTLD_LAZY
        ), let symbol = dlsym(handle, "CoreDisplay_DisplayCreateInfoDictionary") else {
            return nil
        }
        return unsafeBitCast(symbol, to: InfoFunction.self)
    }()

    static func dictionary(for displayID: CGDirectDisplayID) -> NSDictionary? {
        infoFunction?(displayID)?.takeRetainedValue() as NSDictionary?
    }

    static func serialString(for displayID: CGDirectDisplayID) -> String? {
        dictionary(for: displayID).flatMap(serialString(from:))
    }

    static func location(for displayID: CGDirectDisplayID) -> String? {
        dictionary(for: displayID).flatMap(location(from:))
    }

    /// The CoreDisplay dictionary carries the virtual flag even on macOS builds
    /// where `CGDisplayIsVirtualDevice` is no longer exported.
    static func isVirtualDevice(for displayID: CGDirectDisplayID) -> Bool {
        dictionary(for: displayID).map(isVirtualDevice(from:)) ?? false
    }

    static func isAirPlay(for displayID: CGDirectDisplayID) -> Bool {
        dictionary(for: displayID).map(isAirPlay(from:)) ?? false
    }

    /// Whether the display sits behind a real external display engine. Used only
    /// when a panel reports no EDID identity (vendor and model both zero), to
    /// tell a monitor attached through a KVM/dock from a phantom or virtual screen.
    static func hasExternalTransport(for displayID: CGDirectDisplayID) -> Bool {
        dictionary(for: displayID).map(hasExternalTransport(from:)) ?? false
    }

    /// EDID UUID of the panel, read from the framebuffer service without I2C.
    /// It is derived from the monitor's EDID, so it survives port and display
    /// engine changes, unlike `CGDisplayCreateUUIDFromDisplayID`.
    static func edidUUID(for displayID: CGDirectDisplayID) -> String? {
        guard let location = location(for: displayID) else { return nil }
        let service = IORegistryEntryCopyFromPath(kIOMainPortDefault, location as CFString)
        guard service != MACH_PORT_NULL else { return nil }
        defer { IOObjectRelease(service) }
        for key in edidUUIDKeys {
            guard let raw = IORegistryEntryCreateCFProperty(
                service,
                key as CFString,
                kCFAllocatorDefault,
                0
            )?.takeRetainedValue(), let value = raw as? String else { continue }
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        return nil
    }

    static func serialString(from info: NSDictionary) -> String? {
        firstString(in: info, keys: serialStringKeys) { $0 != "0" }
    }

    static func location(from info: NSDictionary) -> String? {
        firstString(in: info, keys: locationKeys)
    }

    static func isVirtualDevice(from info: NSDictionary) -> Bool {
        boolValue(in: info, keys: virtualValueKeys) ?? false
    }

    static func isAirPlay(from info: NSDictionary) -> Bool {
        boolValue(in: info, keys: airPlayValueKeys) ?? false
    }

    static func hasExternalTransport(from info: NSDictionary) -> Bool {
        if let location = location(from: info), location.contains(externalTransportMarker) {
            return true
        }
        return firstString(in: info, keys: caDeviceNameKeys)?
            .hasPrefix(externalDeviceNamePrefix) ?? false
    }

    private static func boolValue(in info: NSDictionary, keys: [String]) -> Bool? {
        for key in keys {
            // CFBoolean bridges to NSNumber, so this covers both flag spellings.
            if let number = info[key] as? NSNumber { return number.boolValue }
        }
        return nil
    }

    private static func firstString(
        in info: NSDictionary,
        keys: [String],
        isAcceptable: (String) -> Bool = { _ in true }
    ) -> String? {
        for key in keys {
            guard let raw = info[key], let value = raw as? String else { continue }
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, isAcceptable(trimmed) else { continue }
            return trimmed
        }
        return nil
    }
}
