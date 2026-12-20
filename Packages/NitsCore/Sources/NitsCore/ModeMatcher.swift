import Foundation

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

/// Chooses the live mode that should replace a saved one.
public enum ModeMatcher {
    /// macOS reports fractional rates (59.94 for 60), so equality is impossible.
    public static let defaultRefreshTolerance: Double = 1.0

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
}
