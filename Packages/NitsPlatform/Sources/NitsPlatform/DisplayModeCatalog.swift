import CoreGraphics
import Foundation
import NitsCore

/// Read-only lookups over the public CoreGraphics mode list and the private
/// WindowServer table.
///
/// Display transactions run their lookups on a background queue, so these helpers
/// are intentionally nonisolated. `DisplayAPI` uses them for snapshots and UI
/// lists; `DisplayTransaction` uses the same matchers for restore, including
/// hidden HiDPI modes that `CGDisplayCopyAllDisplayModes` omits.
enum DisplayModeCatalog {
#if compiler(>=6.4)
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

    static func currentMode(for displayID: CGDirectDisplayID) -> CGDisplayMode? {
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
#else
    static func allModes(for displayID: CGDirectDisplayID) -> [CGDisplayMode] {
        let options = [kCGDisplayShowDuplicateLowResolutionModes as String: kCFBooleanTrue] as CFDictionary
        return CGDisplayCopyAllDisplayModes(displayID, options)?.takeRetainedValue() as? [CGDisplayMode] ?? []
    }

    static func currentMode(for displayID: CGDirectDisplayID) -> CGDisplayMode? {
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
#endif

    /// The `CGDisplayMode` for a descriptor, if CoreGraphics represents it.
    /// Hidden CGS-only modes return `nil` and are applied through `SkyLightAPI`.
    /// Matches by full resolution tuple, never by mode ID alone.
    static func cgMode(
        for displayID: CGDirectDisplayID,
        matching mode: ModeDescriptor
    ) -> CGDisplayMode? {
        allModes(for: displayID).first { descriptor(for: $0) == mode }
    }

    /// Prefers the mode id when the geometry still matches; else the geometry plus
    /// the nearest refresh. Never falls back to a different size or a much lower
    /// rate.
    static func bestCGMode(
        for descriptor: ModeDescriptor,
        in modes: [CGDisplayMode]
    ) -> CGDisplayMode? {
        let saved = SavedDisplayMode(mode: descriptor)
        let exact = modes.first { mode in
            let candidate = Self.descriptor(for: mode)
            return candidate.ioDisplayModeID == descriptor.ioDisplayModeID
                && ModeMatcher.geometryMatches(saved, candidate)
        }
        if let exact { return exact }

        let candidates = modes.compactMap { mode -> (CGDisplayMode, ModeDescriptor)? in
            let candidate = Self.descriptor(for: mode)
            guard ModeMatcher.geometryMatches(saved, candidate) else { return nil }
            return (mode, candidate)
        }
        guard !candidates.isEmpty else { return nil }

        if descriptor.refreshRate <= 0 {
            return candidates.max { $0.1.refreshRate < $1.1.refreshRate }?.0
        }
        let inTolerance = candidates.filter {
            $0.1.refreshRate <= 0
                || abs($0.1.refreshRate - descriptor.refreshRate) <= ModeMatcher.defaultRefreshTolerance
        }
        guard !inTolerance.isEmpty else { return nil }
        return inTolerance.min {
            abs($0.1.refreshRate - descriptor.refreshRate)
                < abs($1.1.refreshRate - descriptor.refreshRate)
        }?.0
    }

    static func bestCGMode(
        for descriptor: ModeDescriptor,
        displayID: CGDirectDisplayID
    ) -> CGDisplayMode? {
        bestCGMode(for: descriptor, in: allModes(for: displayID))
    }

    /// The WindowServer mode matching a descriptor, including modes CoreGraphics
    /// hides. The private table reports the same `ioDisplayModeID` space, but a
    /// saved id is only trusted while geometry and refresh still fit.
    static func cgsMode(
        for descriptor: ModeDescriptor,
        in modes: [CGSDisplayMode]
    ) -> CGSDisplayMode? {
        let usable = modes.filter(\.isUsable)
        guard let match = ModeMatcher.match(
            ModeMatchRequest(from: descriptor),
            in: usable.map(\.descriptor)
        ) else { return nil }
        return usable.first { $0.descriptor == match }
    }

    static func cgsMode(
        for descriptor: ModeDescriptor,
        displayID: CGDirectDisplayID
    ) -> CGSDisplayMode? {
        cgsMode(for: descriptor, in: SkyLightAPI.modes(for: displayID))
    }
}
