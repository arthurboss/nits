import AppKit
import ColorSync
import CoreGraphics
import NitsCore

public struct ConnectedDisplay: Identifiable, Hashable, Sendable {
    public let displayID: CGDirectDisplayID
    public let identity: DisplayIdentity
    public let isMain: Bool
    public let isActive: Bool
    public let currentMode: ModeDescriptor?
    public let modes: [ModeDescriptor]
    /// HiDPI modes WindowServer offers that CoreGraphics omits.
    public let hiddenHiDPIModes: [ModeDescriptor]

    public init(
        displayID: CGDirectDisplayID,
        identity: DisplayIdentity,
        isMain: Bool,
        isActive: Bool,
        currentMode: ModeDescriptor?,
        modes: [ModeDescriptor],
        hiddenHiDPIModes: [ModeDescriptor] = []
    ) {
        self.displayID = displayID
        self.identity = identity
        self.isMain = isMain
        self.isActive = isActive
        self.currentMode = currentMode
        self.modes = modes
        self.hiddenHiDPIModes = hiddenHiDPIModes
    }

    public var id: CGDirectDisplayID { displayID }

    public var name: String {
        let trimmed = identity.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        return "Display \(identity.vendor):\(identity.model)"
    }
}

@MainActor
public enum DisplayAPI {
    public static func snapshot() -> [ConnectedDisplay] {
        let names = localizedNames()
        return onlineDisplayIDs()
            .map { displayID in
                let merged = mergedModes(for: displayID)
                return ConnectedDisplay(
                    displayID: displayID,
                    identity: identity(for: displayID, name: names[displayID] ?? ""),
                    isMain: CGDisplayIsMain(displayID) != 0,
                    isActive: CGDisplayIsActive(displayID) != 0,
                    currentMode: currentMode(for: displayID),
                    modes: merged.modes,
                    hiddenHiDPIModes: merged.hidden
                )
            }
            .sorted { lhs, rhs in
                if lhs.isMain != rhs.isMain { return lhs.isMain }
                return lhs.displayID < rhs.displayID
            }
    }

    public static func onlineDisplayIDs() -> [CGDirectDisplayID] {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &ids, &count) == .success else { return [] }
        return Array(ids.prefix(Int(count)))
    }

    public static func modes(for displayID: CGDirectDisplayID) -> [ModeDescriptor] {
        mergedModes(for: displayID).modes
    }

    /// WindowServer carries GPU-scaled HiDPI modes that CoreGraphics omits.
    /// Merge them so the UI can list and apply them without an override.
    private static func mergedModes(
        for displayID: CGDirectDisplayID
    ) -> (modes: [ModeDescriptor], hidden: [ModeDescriptor]) {
        let visible = DisplayModeCatalog.allModes(for: displayID)
            .filter { DisplayModeCatalog.isUsableForDesktopGUI($0) }
            .map { DisplayModeCatalog.descriptor(for: $0) }

        let aspect = nativeAspect(of: visible)
        let knownIDs = Set(visible.map(\.ioDisplayModeID))
        let hidden = SkyLightAPI.hiddenHiDPIModes(for: displayID, nativeAspect: aspect)
            .filter { !knownIDs.contains($0.modeNumber) }
            .map(\.descriptor)

        return (
            (visible + hidden).sorted(by: modeOrder),
            hidden.sorted(by: modeOrder)
        )
    }

    /// The `CGDisplayMode` for a descriptor, if CoreGraphics represents it.
    /// Hidden CGS-only modes return `nil` and are applied through `SkyLightAPI`.
    /// Matches by full resolution tuple, never by mode ID alone.
    public static func cgMode(
        for displayID: CGDirectDisplayID,
        matching mode: ModeDescriptor
    ) -> CGDisplayMode? {
        DisplayModeCatalog.cgMode(for: displayID, matching: mode)
    }

    public static func currentMode(for displayID: CGDirectDisplayID) -> ModeDescriptor? {
        guard let mode = DisplayModeCatalog.currentMode(for: displayID) else { return nil }
        return DisplayModeCatalog.descriptor(for: mode)
    }

    public static func identity(for displayID: CGDirectDisplayID, name: String = "") -> DisplayIdentity {
        let info = CoreDisplayInfo.dictionary(for: displayID)
        let uuid = CGDisplayCreateUUIDFromDisplayID(displayID).map {
            CFUUIDCreateString(nil, $0.takeRetainedValue()) as String
        }
        let isBuiltin = CGDisplayIsBuiltin(displayID) != 0
        let location = info.flatMap(CoreDisplayInfo.location(from:))
        // The built-in panel keeps its stable CoreGraphics UUID. An external
        // panel without an alphanumeric serial falls back to its EDID UUID,
        // which comes from the monitor and survives port and display engine
        // changes; the connection location is the last resort.
        let serialString = info.flatMap(CoreDisplayInfo.serialString(from:))
            ?? (isBuiltin ? nil : CoreDisplayInfo.edidUUID(for: displayID) ?? location)
        return DisplayIdentity(
            vendor: CGDisplayVendorNumber(displayID),
            model: CGDisplayModelNumber(displayID),
            serial: CGDisplaySerialNumber(displayID),
            serialString: serialString,
            systemUUID: uuid,
            unitNumber: CGDisplayUnitNumber(displayID),
            location: location,
            name: name,
            isBuiltin: isBuiltin
        )
    }

    private static func nativeAspect(of modes: [ModeDescriptor]) -> Double? {
        guard let native = modes.max(by: {
            $0.pixelWidth * $0.pixelHeight < $1.pixelWidth * $1.pixelHeight
        }), native.height > 0 else {
            return nil
        }
        return Double(native.pixelWidth) / Double(native.pixelHeight)
    }

    private static func modeOrder(_ lhs: ModeDescriptor, _ rhs: ModeDescriptor) -> Bool {
        if lhs.width != rhs.width { return lhs.width > rhs.width }
        if lhs.height != rhs.height { return lhs.height > rhs.height }
        if lhs.isHiDPI != rhs.isHiDPI { return lhs.isHiDPI }
        if lhs.refreshRate != rhs.refreshRate { return lhs.refreshRate > rhs.refreshRate }
        return lhs.ioDisplayModeID < rhs.ioDisplayModeID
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

