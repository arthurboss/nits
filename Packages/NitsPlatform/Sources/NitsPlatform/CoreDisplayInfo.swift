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
