import Foundation

/// How a display is attached. AirPlay, Sidecar, DisplayLink and virtual displays can
/// be active without a physical panel, so they never justify turning the built-in off.
public enum DisplayConnectionKind: String, Codable, CaseIterable, Sendable {
    case builtIn
    case displayPort
    case hdmi
    case usbC
    case airPlay
    case sidecar
    case displayLink
    case virtual
    case unknown

    public var isVirtual: Bool {
        switch self {
        case .airPlay, .sidecar, .displayLink, .virtual:
            return true
        case .builtIn, .displayPort, .hdmi, .usbC, .unknown:
            return false
        }
    }

    /// An external that is a real panel. `unknown` is treated as physical: the
    /// classifier only reaches it when no virtual transport marker matched.
    public var isPhysicalExternal: Bool {
        switch self {
        case .displayPort, .hdmi, .usbC, .unknown:
            return true
        case .builtIn, .airPlay, .sidecar, .displayLink, .virtual:
            return false
        }
    }
}

/// One display as seen by the safety rules. Mirrors the CoreGraphics facts the
/// platform layer reads; nothing here touches hardware.
public struct DisplayPresence: Codable, Hashable, Sendable, Identifiable {
    public var displayID: UInt32
    public var persistenceKey: String
    public var kind: DisplayConnectionKind
    public var isOnline: Bool
    public var isActive: Bool
    public var isAsleep: Bool
    public var isMirrored: Bool
    public var isMain: Bool
    public var vendor: UInt32
    public var model: UInt32
    public var name: String

    public init(
        displayID: UInt32,
        persistenceKey: String,
        kind: DisplayConnectionKind,
        isOnline: Bool,
        isActive: Bool,
        isAsleep: Bool = false,
        isMirrored: Bool = false,
        isMain: Bool = false,
        vendor: UInt32 = 0,
        model: UInt32 = 0,
        name: String = ""
    ) {
        self.displayID = displayID
        self.persistenceKey = persistenceKey
        self.kind = kind
        self.isOnline = isOnline
        self.isActive = isActive
        self.isAsleep = isAsleep
        self.isMirrored = isMirrored
        self.isMain = isMain
        self.vendor = vendor
        self.model = model
        self.name = name
    }

    public var id: UInt32 { displayID }

    public var isBuiltin: Bool { kind == .builtIn }

    public var isPhysicalExternalActive: Bool {
        isOnline && isActive && kind.isPhysicalExternal
    }
}

public enum BuiltInDisplayBlockReason: String, Sendable, Equatable {
    case unsupportedPlatform
    case noBuiltInDisplay
    case builtInNotActive
    case fewerThanTwoPhysicalDisplays
    case noPhysicalExternal
    case displaysAsleep

    public var message: String {
        switch self {
        case .unsupportedPlatform:
            return "Turning off the built-in display requires an Apple Silicon Mac."
        case .noBuiltInDisplay:
            return "No built-in display was found."
        case .builtInNotActive:
            return "The built-in display is not active."
        case .fewerThanTwoPhysicalDisplays:
            return "Refusing to turn off: it would leave no physical display."
        case .noPhysicalExternal:
            return "Connect a physical external display first."
        case .displaysAsleep:
            return "Displays are asleep; try again after they wake."
        }
    }
}

public enum BuiltInDisplayAction: Equatable, Sendable {
    case disable(displayID: UInt32)
    case enable(displayID: UInt32)
    case none
    case blocked(BuiltInDisplayBlockReason)
}

/// Remembered state of a built-in display the user turned off: which physical
/// externals were attached at that moment, so the same desk gets the same result
/// when it returns and the built-in comes back when they leave.
public struct ParkedBuiltInRecord: Codable, Hashable, Sendable {
    public var builtInKey: String
    public var companionKeys: [String]
    public var recordedAt: Date

    public init(builtInKey: String, companionKeys: [String], recordedAt: Date = Date()) {
        self.builtInKey = builtInKey
        self.companionKeys = companionKeys.sorted()
        self.recordedAt = recordedAt
    }

    public func containsExternal(_ key: String) -> Bool {
        companionKeys.contains(key)
    }
}

public enum BuiltInDisplayRules {
    public static func builtIn(in displays: [DisplayPresence]) -> DisplayPresence? {
        displays.first { $0.kind == .builtIn }
    }

    /// Keeps a remembered built-in in the presence list when the WindowServer
    /// omits it. A SkyLight-disabled panel can disappear from every CoreGraphics
    /// and SkyLight list; the rules and the reconfiguration gate must still see it
    /// so the unplug can bring it back. An entry with the remembered id is
    /// re-marked as built-in because `CGDisplayIsBuiltin` can answer false on a
    /// stale id.
    public static func ensuringBuiltInPresence(
        _ displays: [DisplayPresence],
        knownBuiltInID: UInt32?,
        persistenceKey: String
    ) -> [DisplayPresence] {
        guard let knownBuiltInID else { return displays }
        if let index = displays.firstIndex(where: { $0.displayID == knownBuiltInID }) {
            var displays = displays
            displays[index].kind = .builtIn
            return displays
        }
        guard !displays.contains(where: { $0.kind == .builtIn }) else { return displays }
        var displays = displays
        displays.append(DisplayPresence(
            displayID: knownBuiltInID,
            persistenceKey: persistenceKey,
            kind: .builtIn,
            isOnline: false,
            isActive: false
        ))
        return displays
    }

    public static func activePhysicalExternals(_ displays: [DisplayPresence]) -> [DisplayPresence] {
        displays.filter(\.isPhysicalExternalActive)
    }

    /// Nits has parked the built-in and no physical external is active any more:
    /// the state unplugging the external that justified the off leaves. macOS can
    /// report that displayless state as displays asleep, which must not keep the
    /// panel off.
    public static func isLoneParkedBuiltIn(_ displays: [DisplayPresence]) -> Bool {
        guard let builtIn = builtIn(in: displays), !builtIn.isOnline else { return false }
        return activePhysicalExternals(displays).isEmpty
    }

    /// Why the built-in may not be turned off right now, or nil when it may.
    public static func disableBlocker(
        displays: [DisplayPresence],
        supportsDisabling: Bool
    ) -> BuiltInDisplayBlockReason? {
        guard supportsDisabling else { return .unsupportedPlatform }
        guard let builtIn = builtIn(in: displays) else { return .noBuiltInDisplay }
        guard builtIn.isOnline && builtIn.isActive else { return .builtInNotActive }
        if displays.contains(where: { $0.isOnline && $0.isActive && $0.isAsleep }) {
            return .displaysAsleep
        }
        let physicalActive = displays.filter { $0.isOnline && $0.isActive && !$0.kind.isVirtual }
        guard physicalActive.count >= 2 else { return .fewerThanTwoPhysicalDisplays }
        guard physicalActive.contains(where: { $0.kind.isPhysicalExternal }) else {
            return .noPhysicalExternal
        }
        return nil
    }

    /// UI gate for the "turn the built-in off" action. `displaysAsleep` comes from
    /// the workspace wake state, which is not part of `DisplayPresence` alone.
    /// Turning the built-in back on never consults this.
    public static func canDisable(
        displays: [DisplayPresence],
        supportsDisabling: Bool,
        displaysAsleep: Bool = false
    ) -> Bool {
        guard !displaysAsleep else { return false }
        return disableBlocker(displays: displays, supportsDisabling: supportsDisabling) == nil
    }

    /// The manual toggle: a disabled built-in is brought back, an active one is
    /// turned off if every safety rule allows it.
    public static func manualAction(
        displays: [DisplayPresence],
        supportsDisabling: Bool
    ) -> BuiltInDisplayAction {
        guard supportsDisabling else { return .blocked(.unsupportedPlatform) }
        guard let builtIn = builtIn(in: displays) else { return .blocked(.noBuiltInDisplay) }
        if !builtIn.isOnline {
            return .enable(displayID: builtIn.displayID)
        }
        guard builtIn.isActive else { return .blocked(.builtInNotActive) }
        if let blocker = disableBlocker(displays: displays, supportsDisabling: supportsDisabling) {
            return .blocked(blocker)
        }
        return .disable(displayID: builtIn.displayID)
    }

    /// The automatic rule. `parked` limits the trigger to the externals that were
    /// attached when the user last turned the built-in off; without a record (and
    /// with the switch on) any physical external counts.
    ///
    /// A built-in that is off is only brought back by this rule when the display
    /// set no longer justifies it; it never turns a display on while the external
    /// is still there.
    public static func autoAction(
        displays: [DisplayPresence],
        autoTurnOffEnabled: Bool,
        parked: ParkedBuiltInRecord?,
        supportsDisabling: Bool
    ) -> BuiltInDisplayAction {
        guard supportsDisabling else { return .blocked(.unsupportedPlatform) }
        guard let builtIn = builtIn(in: displays) else { return .none }
        guard !displays.contains(where: { $0.isOnline && $0.isActive && $0.isAsleep }) else {
            return .none
        }

        let externals = activePhysicalExternals(displays)
        let matchingExternals: [DisplayPresence]
        if autoTurnOffEnabled {
            matchingExternals = externals
        } else if let parked {
            matchingExternals = externals.filter { parked.containsExternal($0.persistenceKey) }
        } else {
            matchingExternals = []
        }

        if !builtIn.isOnline {
            return matchingExternals.isEmpty
                ? .enable(displayID: builtIn.displayID)
                : .none
        }
        guard builtIn.isActive else { return .none }
        guard !matchingExternals.isEmpty else { return .none }
        if let blocker = disableBlocker(displays: displays, supportsDisabling: supportsDisabling) {
            return .blocked(blocker)
        }
        return .disable(displayID: builtIn.displayID)
    }

    /// Builds the record after a successful disable, merging with an earlier record
    /// so each monitor only has to be plugged in once.
    public static func parkedRecord(
        afterDisablingBuiltIn displays: [DisplayPresence],
        existing: ParkedBuiltInRecord?,
        at date: Date = Date()
    ) -> ParkedBuiltInRecord? {
        guard let builtIn = builtIn(in: displays) else { return nil }
        let companions = activePhysicalExternals(displays).map(\.persistenceKey)
        let merged = Array(Set(companions + (existing?.companionKeys ?? []))).sorted()
        guard !merged.isEmpty else { return nil }
        return ParkedBuiltInRecord(
            builtInKey: builtIn.persistenceKey,
            companionKeys: merged,
            recordedAt: date
        )
    }
}

/// Known reconnect failures on base M3 portables. Detection is by model identifier:
/// RAM is not exposed to apps, so every M3 MacBook Air and the entry M3 Pro 14-inch
/// are treated as caution.
public enum BuiltInDisplayCaution: String, Codable, Sendable, Equatable {
    case standard
    case m3PortableReconnectRisk

    public var warningText: String? {
        switch self {
        case .standard:
            return nil
        case .m3PortableReconnectRisk:
            return "Some M3 MacBook Air and entry M3 Pro models have failed to bring the built-in display back after turning it off. Save your work first; if it does not return, reconnect the external display or restart."
        }
    }
}

public enum MacHardwareRisk {
    /// Mac15,12 and Mac15,13: 13-inch and 15-inch MacBook Air (M3).
    /// Mac15,6 and Mac15,7: 14-inch and 16-inch MacBook Pro (M3 Pro, entry).
    public static let riskyModelIdentifiers: Set<String> = [
        "Mac15,6", "Mac15,7", "Mac15,12", "Mac15,13",
    ]

    public static func caution(forModelIdentifier identifier: String) -> BuiltInDisplayCaution {
        riskyModelIdentifiers.contains(identifier.trimmingCharacters(in: .whitespacesAndNewlines))
            ? .m3PortableReconnectRisk
            : .standard
    }
}
