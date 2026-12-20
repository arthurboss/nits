import Testing
@testable import NitsCore

@Suite("Mode matcher")
struct ModeMatcherTests {
    private func mode(
        id: Int32,
        width: Int = 1920,
        height: Int = 1080,
        pixelWidth: Int = 1920,
        pixelHeight: Int = 1080,
        refresh: Double = 60
    ) -> ModeDescriptor {
        ModeDescriptor(
            ioDisplayModeID: id,
            width: width,
            height: height,
            pixelWidth: pixelWidth,
            pixelHeight: pixelHeight,
            refreshRate: refresh
        )
    }

    private func request(
        width: Int = 1920,
        height: Int = 1080,
        pixelWidth: Int = 1920,
        pixelHeight: Int = 1080,
        refresh: Double = 60,
        id: Int32? = nil
    ) -> ModeMatchRequest {
        ModeMatchRequest(
            width: width,
            height: height,
            pixelWidth: pixelWidth,
            pixelHeight: pixelHeight,
            refreshRate: refresh,
            ioDisplayModeID: id
        )
    }

    @Test("A preferred mode ID wins while its resolution tuple still matches")
    func preferredIDWins() {
        let modes = [
            mode(id: 10, refresh: 60),
            mode(id: 11, refresh: 60),
            mode(id: 12, refresh: 60)
        ]
        #expect(ModeMatcher.match(request(id: 11), in: modes)?.ioDisplayModeID == 11)
    }

    @Test("A mode ID reused for a different refresh rate is ignored")
    func reusedIDWithDifferentRefresh() {
        let modes = [
            mode(id: 15, refresh: 120),
            mode(id: 16, refresh: 60)
        ]
        #expect(ModeMatcher.match(request(refresh: 60, id: 15), in: modes)?.ioDisplayModeID == 16)
    }

    @Test("A stale mode ID is ignored in favour of the resolution tuple")
    func staleIDIgnored() {
        let modes = [
            mode(id: 10, width: 1280, height: 720, pixelWidth: 1280, pixelHeight: 720, refresh: 60),
            mode(id: 11, width: 1920, height: 1080, refresh: 60)
        ]
        // ID 10 no longer has 1920x1080; the matcher must not return it.
        let match = ModeMatcher.match(request(id: 10), in: modes)
        #expect(match?.ioDisplayModeID == 11)
    }

    @Test("Nearest refresh rate within tolerance is selected")
    func nearestRefresh() {
        let modes = [
            mode(id: 20, refresh: 24),
            mode(id: 21, refresh: 30),
            mode(id: 22, refresh: 59.94),
            mode(id: 23, refresh: 60)
        ]
        // 60.0 and 59.94 are 0.06 apart; the exact rate wins on the smaller delta.
        #expect(ModeMatcher.match(request(refresh: 60), in: modes)?.ioDisplayModeID == 23)
        // 59.94 requested: exact match.
        #expect(ModeMatcher.match(request(refresh: 59.94), in: modes)?.ioDisplayModeID == 22)
    }

    @Test("A refresh rate outside tolerance returns nil, never 30 Hz")
    func noLowRefreshFallback() {
        let modes = [
            mode(id: 30, refresh: 30),
            mode(id: 31, width: 1280, height: 720, pixelWidth: 1280, pixelHeight: 720, refresh: 60)
        ]
        #expect(ModeMatcher.match(request(refresh: 60), in: modes) == nil)
    }

    @Test("A zero refresh rate is a wildcard")
    func zeroRefreshWildcard() {
        let modes = [
            mode(id: 40, refresh: 0),
            mode(id: 41, refresh: 120),
            mode(id: 42, refresh: 60)
        ]
        #expect(ModeMatcher.match(request(refresh: 0), in: modes)?.ioDisplayModeID == 41)
        // A zero-rate mode also satisfies a concrete request when nothing better exists.
        let onlyUnknown = [mode(id: 40, refresh: 0)]
        #expect(ModeMatcher.match(request(refresh: 60), in: onlyUnknown)?.ioDisplayModeID == 40)
    }

    @Test("An unknown rate does not mask an unavailable requested rate")
    func unknownRateDoesNotMask() {
        let modes = [
            mode(id: 52, refresh: 0),
            mode(id: 53, refresh: 30)
        ]
        #expect(ModeMatcher.match(request(refresh: 60), in: modes) == nil)
    }

    @Test("A known refresh rate beats an unknown one")
    func knownRefreshPreferred() {
        let modes = [
            mode(id: 50, refresh: 0),
            mode(id: 51, refresh: 59.94)
        ]
        #expect(ModeMatcher.match(request(refresh: 60), in: modes)?.ioDisplayModeID == 51)
    }

    @Test("HiDPI and low-resolution tuples stay distinct")
    func geometryDistinguishesHiDPI() {
        let modes = [
            mode(id: 60, pixelWidth: 1920, pixelHeight: 1080),
            mode(id: 61, pixelWidth: 3840, pixelHeight: 2160)
        ]
        #expect(ModeMatcher.match(request(), in: modes)?.ioDisplayModeID == 60)
        #expect(
            ModeMatcher.match(
                request(pixelWidth: 3840, pixelHeight: 2160),
                in: modes
            )?.ioDisplayModeID == 61
        )
    }

    @Test("A different resolution never matches")
    func noResolutionFallback() {
        let modes = [mode(id: 70, width: 1280, height: 720, pixelWidth: 1280, pixelHeight: 720)]
        #expect(ModeMatcher.match(request(), in: modes) == nil)
        #expect(ModeMatcher.match(request(refresh: 0), in: modes) == nil)
    }

    @Test("Tolerance boundaries are inclusive")
    func toleranceBoundary() {
        let modes = [mode(id: 80, refresh: 59.5)]
        #expect(ModeMatcher.match(request(refresh: 60), in: modes, tolerance: 0.5) != nil)
        #expect(ModeMatcher.match(request(refresh: 60), in: modes, tolerance: 0.49) == nil)
    }

    @Test("Refresh matching treats zero as a wildcard")
    func refreshMatchesZero() {
        #expect(ModeMatcher.refreshMatches(0, 60))
        #expect(ModeMatcher.refreshMatches(60, 0))
        #expect(ModeMatcher.refreshMatches(59.94, 60))
        #expect(!ModeMatcher.refreshMatches(59.94, 61))
    }

    @Test("Equal deltas choose a deterministic mode ID")
    func deterministicTieBreak() {
        let modes = [
            mode(id: 90, refresh: 59.5),
            mode(id: 91, refresh: 60.5)
        ]
        // Both are 0.5 away; the higher refresh rate wins the tie.
        #expect(ModeMatcher.match(request(refresh: 60), in: modes)?.ioDisplayModeID == 91)
    }
}
