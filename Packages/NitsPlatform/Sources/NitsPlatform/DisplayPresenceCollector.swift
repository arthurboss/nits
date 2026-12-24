import AppKit
import CoreGraphics
import Foundation
import NitsCore
import os

/// Reads the display facts the built-in display safety rules need.
///
/// Disabled displays are included: `SLSGetDisplayList` keeps listing a display that
/// has been turned off, while `CGGetOnlineDisplayList` drops it. Transport detection
/// uses the only identifiers the public API exposes; a display with no virtual marker
/// is treated as physical, because that is the conservative choice for the rule
/// ("an external is there, keep the built-in off").
@MainActor
public enum DisplayPresenceCollector {
    private static let log = Logger(subsystem: "com.arthurboss.nits", category: "display")

    public static func snapshot(shim: SkyLightDisplayEnabled = .shared) -> [DisplayPresence] {
        let names = localizedNames()
        let online = Set(DisplayAPI.onlineDisplayIDs())
        let active = Set(activeDisplayIDs())
        let skyLightIDs = shim.allDisplayIDs()
        let ids = Array(Set(skyLightIDs).union(online))
        log.debug("snapshot sls=\(skyLightIDs.sorted(), privacy: .public) online=\(online.sorted(), privacy: .public) active=\(active.sorted(), privacy: .public)")

        return ids.map { displayID in
            let isOnline = online.contains(displayID)
            let isBuiltIn = CGDisplayIsBuiltin(displayID) != 0
            let vendor = CGDisplayVendorNumber(displayID)
            let model = CGDisplayModelNumber(displayID)
            let name = names[displayID] ?? ""
            let identity = DisplayAPI.identity(for: displayID, name: name)
            let kind = classify(
                isBuiltIn: isBuiltIn,
                vendor: vendor,
                model: model,
                name: name,
                isVirtualHint: DisplayTopology.isVirtual(displayID),
                hasPhysicalTransport: CoreDisplayInfo.hasExternalTransport(for: displayID),
                hasPlausibleMode: hasPlausibleDesktopMode(displayID)
            )
            return DisplayPresence(
                displayID: displayID,
                persistenceKey: identity.persistenceKey,
                kind: kind,
                isOnline: isOnline,
                isActive: active.contains(displayID),
                isAsleep: CGDisplayIsAsleep(displayID) != 0,
                isMirrored: CGDisplayIsInMirrorSet(displayID) != 0,
                isMain: CGDisplayIsMain(displayID) != 0,
                vendor: vendor,
                model: model,
                name: name
            )
        }
        .sorted { $0.displayID < $1.displayID }
    }

    public static func classify(
        isBuiltIn: Bool,
        vendor: UInt32,
        model: UInt32,
        name: String,
        isVirtualHint: Bool = false,
        hasPhysicalTransport: Bool = false,
        hasPlausibleMode: Bool = true
    ) -> DisplayConnectionKind {
        if isBuiltIn { return .builtIn }
        // DisplayLink USB adapters report the DisplayLink vendor id.
        if vendor == 0x17E9 { return .displayLink }
        let lowered = name.lowercased()
        if lowered.contains("sidecar") { return .sidecar }
        if lowered.contains("airplay") { return .airPlay }
        // AirPlay, Sidecar and virtual screens are not always marked by vendor or
        // transport, but their names and identities are reliable enough to keep
        // them from satisfying the "physical external" safety rule.
        if isVirtualHint
            || virtualNameMarkers.contains(where: { lowered.contains($0) }) {
            return .virtual
        }
        // A panel with no EDID identity reports zero vendor and model. That is
        // either a phantom/virtual screen or a real monitor behind a KVM, dock or
        // capture adapter that does not pass EDID through. Only a genuine external
        // display engine with a usable desktop mode proves the physical panel;
        // everything else fails closed as virtual.
        if vendor == 0 && model == 0 {
            return hasPhysicalTransport && hasPlausibleMode ? .unknown : .virtual
        }
        // No public transport query exists. Everything left is a real panel or a
        // virtual display we cannot distinguish; treat it as physical, which is
        // the conservative choice for the built-in-off rule.
        return .unknown
    }

    private static let virtualNameMarkers = [
        "virtual", "betterdisplay", "dummy", "deskpad", "spacedesk", "ipad",
    ]

    /// Phantoms report a 1x1 mode; a real panel drives at least a desktop-sized
    /// mode. A display with no current mode cannot prove it is physical.
    private static func hasPlausibleDesktopMode(_ displayID: CGDirectDisplayID) -> Bool {
        guard let mode = DisplayModeCatalog.currentMode(for: displayID) else { return false }
        let descriptor = DisplayModeCatalog.descriptor(for: mode)
        return descriptor.width > 1 && descriptor.height > 1
    }

    private static func activeDisplayIDs() -> [CGDirectDisplayID] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else {
            return []
        }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else {
            return []
        }
        return Array(ids.prefix(Int(count)))
    }
    private static func localizedNames() -> [CGDirectDisplayID: String] {
        var names: [CGDirectDisplayID: String] = [:]
        for screen in NSScreen.screens {
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                continue
            }
            names[number.uint32Value] = screen.localizedName
        }
        return names
    }
}
