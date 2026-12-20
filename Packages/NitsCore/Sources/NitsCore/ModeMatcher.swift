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

    public static func matchesGeometry(_ mode: ModeDescriptor, _ request: ModeMatchRequest) -> Bool {
        mode.width == request.width
            && mode.height == request.height
            && mode.pixelWidth == request.pixelWidth
            && mode.pixelHeight == request.pixelHeight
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
