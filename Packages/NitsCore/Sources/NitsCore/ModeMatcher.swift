import Foundation

/// A request for a display mode, expressed by attributes instead of a volatile
/// `ioDisplayModeID`.
public struct ModeMatchRequest: Hashable, Sendable {
    public var width: Int
    public var height: Int
    public var pixelWidth: Int
    public var pixelHeight: Int
    /// Requested refresh rate in hertz. `0` means "any refresh rate".
    public var refreshRate: Double
    /// Preferred mode ID. Only used while the mode still has the requested
    /// resolution tuple, because macOS renumbers mode IDs whenever the mode list
    /// is rebuilt.
    public var ioDisplayModeID: Int32?

    public init(
        width: Int,
        height: Int,
        pixelWidth: Int,
        pixelHeight: Int,
        refreshRate: Double,
        ioDisplayModeID: Int32? = nil
    ) {
        self.width = width
        self.height = height
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.refreshRate = refreshRate
        self.ioDisplayModeID = ioDisplayModeID
    }

    public init(from mode: ModeDescriptor, refreshRate: Double? = nil) {
        self.init(
            width: mode.width,
            height: mode.height,
            pixelWidth: mode.pixelWidth,
            pixelHeight: mode.pixelHeight,
            refreshRate: refreshRate ?? mode.refreshRate,
            ioDisplayModeID: mode.ioDisplayModeID
        )
    }
}

/// A display mode as it is written to disk.
///
/// `ioDisplayModeID` is volatile: macOS renumbers modes whenever the mode list is
/// rebuilt (reconnect, sleep/wake, HiDPI override changes), so a saved ID is only
/// trusted while the mode still has the same geometry. The geometry tuple plus the
/// refresh rate is the durable part.
public struct SavedDisplayMode: Codable, Hashable, Sendable {
    public var width: Int
    public var height: Int
    public var pixelWidth: Int
    public var pixelHeight: Int
    /// Refresh rate in hertz; 0 means the display does not report one.
    public var refreshRate: Double
    public var ioDisplayModeID: Int32
    /// Backing scale captured with the mode (pixelWidth / width).
    public var scale: Double

    public init(
        width: Int,
        height: Int,
        pixelWidth: Int,
        pixelHeight: Int,
        refreshRate: Double,
        ioDisplayModeID: Int32 = 0,
        scale: Double? = nil
    ) {
        self.width = width
        self.height = height
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.refreshRate = refreshRate
        self.ioDisplayModeID = ioDisplayModeID
        self.scale = scale ?? (width > 0 ? Double(pixelWidth) / Double(width) : 1)
    }

    public init(mode: ModeDescriptor) {
        self.init(
            width: mode.width,
            height: mode.height,
            pixelWidth: mode.pixelWidth,
            pixelHeight: mode.pixelHeight,
            refreshRate: mode.refreshRate,
            ioDisplayModeID: mode.ioDisplayModeID
        )
    }

    public var isHiDPI: Bool { pixelWidth > width }

    public var resolutionLabel: String {
        "\(width) × \(height)\(isHiDPI ? " HiDPI" : "")"
    }

    public var refreshLabel: String? {
        guard refreshRate > 0 else { return nil }
        let rounded = refreshRate.rounded()
        if abs(refreshRate - rounded) < 0.01 {
            return "\(Int(rounded)) Hz"
        }
        return String(format: "%.2f Hz", refreshRate)
    }

    private enum CodingKeys: String, CodingKey {
        case width, height, pixelWidth, pixelHeight, refreshRate, ioDisplayModeID, scale
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let width = try container.decodeIfPresent(Int.self, forKey: .width) ?? 0
        let height = try container.decodeIfPresent(Int.self, forKey: .height) ?? 0
        let pixelWidth = try container.decodeIfPresent(Int.self, forKey: .pixelWidth) ?? width
        let pixelHeight = try container.decodeIfPresent(Int.self, forKey: .pixelHeight) ?? height
        self.width = width
        self.height = height
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.refreshRate = try container.decodeIfPresent(Double.self, forKey: .refreshRate) ?? 0
        self.ioDisplayModeID = try container.decodeIfPresent(Int32.self, forKey: .ioDisplayModeID) ?? 0
        self.scale = try container.decodeIfPresent(Double.self, forKey: .scale)
            ?? (width > 0 ? Double(pixelWidth) / Double(width) : 1)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(width, forKey: .width)
        try container.encode(height, forKey: .height)
        try container.encode(pixelWidth, forKey: .pixelWidth)
        try container.encode(pixelHeight, forKey: .pixelHeight)
        try container.encode(refreshRate, forKey: .refreshRate)
        try container.encode(ioDisplayModeID, forKey: .ioDisplayModeID)
        try container.encode(scale, forKey: .scale)
    }
}

/// Chooses a display mode by resolution and nearest refresh rate.
///
/// Selection rules follow the approach documented by Crisp (MIT) and
/// displayplacer (MIT), reimplemented for value-type mode descriptors.
///
/// The algorithm never matches by array index and never falls back to a
/// different resolution, a low refresh rate such as 30 Hz, or a non-native
/// mode. When nothing matches, callers must leave the current mode alone.
public enum ModeMatcher {
    /// Refresh rates are matched within this many hertz. macOS reports
    /// fractional rates (59.94 for 60), so an exact comparison would fail.
    public static let defaultRefreshTolerance: Double = 0.75

    public static func match(
        _ request: ModeMatchRequest,
        in modes: [ModeDescriptor],
        tolerance: Double = defaultRefreshTolerance
    ) -> ModeDescriptor? {
        let candidates = modes.filter { matchesGeometry($0, request) }
        guard !candidates.isEmpty else { return nil }

        // A mode ID is only trustworthy while the mode still has the requested
        // resolution tuple. Re-enumeration renumbers IDs, so a stale ID can
        // otherwise point at a completely different mode.
        if let preferredID = request.ioDisplayModeID,
           let exact = candidates.first(where: {
               $0.ioDisplayModeID == preferredID
                   && refreshMatches($0.refreshRate, request.refreshRate, tolerance: tolerance)
           }) {
            return exact
        }

        if request.refreshRate <= 0 {
            return candidates.max(by: isHigherPriorityForWildcard)
        }

        let knownRefresh = candidates.filter { $0.refreshRate > 0 }
        if let nearest = nearestRefresh(to: request.refreshRate, in: knownRefresh, tolerance: tolerance) {
            return nearest
        }

        // Panels that do not report a refresh rate use 0 as "display default".
        // Accept an unknown rate only when no mode reports one at all; a known
        // rate outside the tolerance means the requested rate is unavailable,
        // and callers must leave the current mode alone.
        guard knownRefresh.isEmpty else { return nil }
        return candidates.first(where: { $0.refreshRate <= 0 })
    }

    /// Matches a saved mode against the live list.
    ///
    /// A saved `ioDisplayModeID` is trusted only when the geometry still matches.
    /// Otherwise the geometry tuple is matched and the nearest refresh rate is
    /// chosen. When the saved refresh rate is known, a candidate outside the
    /// tolerance is rejected: a 60 Hz mode never silently becomes 30 Hz. A missing
    /// match returns nil, which means "leave the current mode alone".
    public static func match(
        saved: SavedDisplayMode,
        in modes: [ModeDescriptor],
        refreshTolerance: Double = defaultRefreshTolerance
    ) -> ModeDescriptor? {
        let sameGeometry = modes.filter { geometryMatches(saved, $0) }
        guard !sameGeometry.isEmpty else { return nil }

        if saved.ioDisplayModeID != 0,
           let exact = sameGeometry.first(where: { $0.ioDisplayModeID == saved.ioDisplayModeID }) {
            return exact
        }

        if saved.refreshRate <= 0 {
            return sameGeometry.max { lhs, rhs in lhs.refreshRate < rhs.refreshRate }
        }

        let candidates = sameGeometry.filter { candidate in
            candidate.refreshRate <= 0 || abs(candidate.refreshRate - saved.refreshRate) <= refreshTolerance
        }
        guard !candidates.isEmpty else { return nil }
        return candidates.min { lhs, rhs in
            abs(lhs.refreshRate - saved.refreshRate) < abs(rhs.refreshRate - saved.refreshRate)
        }
    }

    public static func matchesGeometry(_ mode: ModeDescriptor, _ request: ModeMatchRequest) -> Bool {
        mode.width == request.width
            && mode.height == request.height
            && mode.pixelWidth == request.pixelWidth
            && mode.pixelHeight == request.pixelHeight
    }

    public static func geometryMatches(_ saved: SavedDisplayMode, _ mode: ModeDescriptor) -> Bool {
        saved.width == mode.width
            && saved.height == mode.height
            && saved.pixelWidth == mode.pixelWidth
            && saved.pixelHeight == mode.pixelHeight
    }

    /// True when applying `target` would actually change the current mode. Keeps the
    /// reconnect path from re-committing the mode a display already has.
    public static func shouldApply(
        current: ModeDescriptor,
        target: ModeDescriptor,
        refreshTolerance: Double = defaultRefreshTolerance
    ) -> Bool {
        if current.width != target.width
            || current.height != target.height
            || current.pixelWidth != target.pixelWidth
            || current.pixelHeight != target.pixelHeight {
            return true
        }
        if current.ioDisplayModeID == target.ioDisplayModeID { return false }
        if current.refreshRate <= 0 || target.refreshRate <= 0 { return false }
        return abs(current.refreshRate - target.refreshRate) > refreshTolerance
    }

    /// `true` when two refresh rates are compatible. A rate of `0` means the
    /// display does not report a rate and matches anything.
    public static func refreshMatches(
        _ lhs: Double,
        _ rhs: Double,
        tolerance: Double = defaultRefreshTolerance
    ) -> Bool {
        if lhs <= 0 || rhs <= 0 { return true }
        return abs(lhs - rhs) <= tolerance
    }

    private static func nearestRefresh(
        to requested: Double,
        in candidates: [ModeDescriptor],
        tolerance: Double
    ) -> ModeDescriptor? {
        var best: ModeDescriptor?
        var bestDelta = Double.greatestFiniteMagnitude
        for mode in candidates {
            let delta = abs(mode.refreshRate - requested)
            guard delta <= tolerance else { continue }
            if delta < bestDelta
                || (delta == bestDelta && mode.refreshRate > (best?.refreshRate ?? 0))
                || (delta == bestDelta && mode.refreshRate == best?.refreshRate
                    && mode.ioDisplayModeID < (best?.ioDisplayModeID ?? .max)) {
                best = mode
                bestDelta = delta
            }
        }
        return best
    }

    /// Highest refresh rate wins; ties break deterministically by mode ID.
    private static func isHigherPriorityForWildcard(_ lhs: ModeDescriptor, _ rhs: ModeDescriptor) -> Bool {
        if lhs.refreshRate != rhs.refreshRate {
            return lhs.refreshRate < rhs.refreshRate
        }
        return lhs.ioDisplayModeID > rhs.ioDisplayModeID
    }
}
