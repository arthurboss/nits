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

    public init(
        displayID: CGDirectDisplayID,
        identity: DisplayIdentity,
        isMain: Bool,
        isActive: Bool,
        currentMode: ModeDescriptor?,
        modes: [ModeDescriptor]
    ) {
        self.displayID = displayID
        self.identity = identity
        self.isMain = isMain
        self.isActive = isActive
        self.currentMode = currentMode
        self.modes = modes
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
                ConnectedDisplay(
                    displayID: displayID,
                    identity: identity(for: displayID, name: names[displayID] ?? ""),
                    isMain: CGDisplayIsMain(displayID) != 0,
                    isActive: CGDisplayIsActive(displayID) != 0,
                    currentMode: currentMode(for: displayID),
                    modes: modes(for: displayID)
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
        allModes(for: displayID)
            .filter { isUsableForDesktopGUI($0) }
            .map(descriptor(for:))
    }

    public static func currentMode(for displayID: CGDirectDisplayID) -> ModeDescriptor? {
        guard let mode = copyCurrentMode(for: displayID) else { return nil }
        return descriptor(for: mode)
    }

    public static func identity(for displayID: CGDirectDisplayID, name: String = "") -> DisplayIdentity {
        let uuid = CGDisplayCreateUUIDFromDisplayID(displayID).map {
            CFUUIDCreateString(nil, $0.takeRetainedValue()) as String
        }
        return DisplayIdentity(
            vendor: CGDisplayVendorNumber(displayID),
            model: CGDisplayModelNumber(displayID),
            serial: CGDisplaySerialNumber(displayID),
            serialString: nil,
            systemUUID: uuid,
            unitNumber: CGDisplayUnitNumber(displayID),
            location: nil,
            name: name,
            isBuiltin: CGDisplayIsBuiltin(displayID) != 0
        )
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

#if compiler(>=6.4)
// Xcode 27 / macOS 27 SDK replaces the C accessors with Swift members and
// drops Unmanaged wrapping; keep the older SDK path below for Xcode 26 CI.
private extension DisplayAPI {
    static func allModes(for displayID: CGDirectDisplayID) -> [CGDisplayMode] {
        let options = [kCGDisplayShowDuplicateLowResolutionModes as String: kCFBooleanTrue] as CFDictionary
        guard let rawModes = CGDisplayCopyAllDisplayModes(displayID, options) else { return [] }
        var modes: [CGDisplayMode] = []
        modes.reserveCapacity(CFArrayGetCount(rawModes))
        for index in 0..<CFArrayGetCount(rawModes) {
            guard let pointer = CFArrayGetValueAtIndex(rawModes, index) else { continue }
            modes.append(unsafeBitCast(pointer, to: CGDisplayMode.self))
        }
        return modes
    }

    static func copyCurrentMode(for displayID: CGDirectDisplayID) -> CGDisplayMode? {
        CGDisplayCopyDisplayMode(displayID)
    }

    static func isUsableForDesktopGUI(_ mode: CGDisplayMode) -> Bool {
        mode.isUsableForDesktopGUI()
    }

    static func descriptor(for mode: CGDisplayMode) -> ModeDescriptor {
        ModeDescriptor(
            ioDisplayModeID: mode.ioDisplayModeID,
            width: mode.width,
            height: mode.height,
            pixelWidth: mode.pixelWidth,
            pixelHeight: mode.pixelHeight,
            refreshRate: mode.refreshRate
        )
    }
}
#else
private extension DisplayAPI {
    static func allModes(for displayID: CGDirectDisplayID) -> [CGDisplayMode] {
        let options = [kCGDisplayShowDuplicateLowResolutionModes as String: kCFBooleanTrue] as CFDictionary
        return CGDisplayCopyAllDisplayModes(displayID, options)?.takeRetainedValue() as? [CGDisplayMode] ?? []
    }

    static func copyCurrentMode(for displayID: CGDirectDisplayID) -> CGDisplayMode? {
        CGDisplayCopyDisplayMode(displayID)?.takeRetainedValue()
    }

    static func isUsableForDesktopGUI(_ mode: CGDisplayMode) -> Bool {
        CGDisplayModeIsUsableForDesktopGUI(mode)
    }

    static func descriptor(for mode: CGDisplayMode) -> ModeDescriptor {
        ModeDescriptor(
            ioDisplayModeID: CGDisplayModeGetIODisplayModeID(mode),
            width: CGDisplayModeGetWidth(mode),
            height: CGDisplayModeGetHeight(mode),
            pixelWidth: CGDisplayModeGetPixelWidth(mode),
            pixelHeight: CGDisplayModeGetPixelHeight(mode),
            refreshRate: CGDisplayModeGetRefreshRate(mode)
        )
    }
}
#endif
