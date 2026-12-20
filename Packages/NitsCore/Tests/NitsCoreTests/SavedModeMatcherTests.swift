import Foundation
import Testing
@testable import NitsCore

@Suite("Saved mode matching")
struct SavedModeMatcherTests {
    private func mode(
        id: Int32,
        width: Int = 1920,
        height: Int = 1080,
        pixelWidth: Int = 1920,
        pixelHeight: Int = 1080,
        hz: Double = 60
    ) -> ModeDescriptor {
        ModeDescriptor(
            ioDisplayModeID: id,
            width: width,
            height: height,
            pixelWidth: pixelWidth,
            pixelHeight: pixelHeight,
            refreshRate: hz
        )
    }

    private func saved(_ mode: ModeDescriptor) -> SavedDisplayMode {
        SavedDisplayMode(mode: mode)
    }

    @Test("A saved ioDisplayModeID is used while its geometry still matches")
    func exactIDWins() {
        let target = mode(id: 42, hz: 59.94)
        let other = mode(id: 43, hz: 60)
        #expect(ModeMatcher.match(saved: saved(target), in: [other, target]) == target)
    }

    @Test("A stale ioDisplayModeID falls back to geometry and nearest refresh")
    func staleIDFallsBackToTuple() {
        let old = mode(id: 7, width: 2560, height: 1440, pixelWidth: 5120, pixelHeight: 2880, hz: 144)
        let at60 = mode(id: 90, width: 2560, height: 1440, pixelWidth: 5120, pixelHeight: 2880, hz: 60)
        let at144 = mode(id: 91, width: 2560, height: 1440, pixelWidth: 5120, pixelHeight: 2880, hz: 143.97)
        #expect(ModeMatcher.match(saved: saved(old), in: [at60, at144]) == at144)
    }

    @Test("A 60 Hz mode never degrades to 30 Hz")
    func refusesLowRefreshFallback() {
        let old = mode(id: 1, width: 3840, height: 2160, pixelWidth: 3840, pixelHeight: 2160, hz: 60)
        let onlyThirty = mode(id: 2, width: 3840, height: 2160, pixelWidth: 3840, pixelHeight: 2160, hz: 30)
        #expect(ModeMatcher.match(saved: saved(old), in: [onlyThirty]) == nil)
    }

    @Test("The nearest refresh inside the tolerance wins")
    func nearestRefresh() {
        let old = mode(id: 0, hz: 120)
        let at100 = mode(id: 1, hz: 100)
        let at119 = mode(id: 2, hz: 119.88)
        let at144 = mode(id: 3, hz: 144)
        #expect(ModeMatcher.match(saved: saved(old), in: [at100, at144, at119]) == at119)
    }

    @Test("A saved mode without a refresh rate takes the fastest equivalent")
    func unknownRefreshTakesFastest() {
        let old = mode(id: 0, hz: 0)
        let at60 = mode(id: 1, hz: 60)
        let at120 = mode(id: 2, hz: 120)
        #expect(ModeMatcher.match(saved: saved(old), in: [at60, at120]) == at120)
    }

    @Test("A different resolution is never a match")
    func differentGeometryDoesNotMatch() {
        let old = mode(id: 1, width: 1920, height: 1080, pixelWidth: 3840, pixelHeight: 2160)
        let lowDPI = mode(id: 2, width: 1920, height: 1080, pixelWidth: 1920, pixelHeight: 1080)
        let otherSize = mode(id: 3, width: 1280, height: 720, pixelWidth: 1280, pixelHeight: 720)
        #expect(ModeMatcher.match(saved: saved(old), in: [lowDPI, otherSize]) == nil)
    }

    @Test("Applying the current mode is a no-op")
    func shouldApplySkipsCurrentMode() {
        let current = mode(id: 5, hz: 60)
        #expect(!ModeMatcher.shouldApply(current: current, target: current))
        #expect(ModeMatcher.shouldApply(current: current, target: mode(id: 5, width: 2560, height: 1440, pixelWidth: 2560, pixelHeight: 1440)))
        #expect(ModeMatcher.shouldApply(current: current, target: mode(id: 6, hz: 120)))
    }

    @Test("Saved modes decode with the fields older records may not have")
    func backwardCompatibleDecoding() throws {
        let json = #"{"width":1920,"height":1080,"refreshRate":60,"ioDisplayModeID":12}"#
        let decoded = try JSONDecoder().decode(SavedDisplayMode.self, from: Data(json.utf8))
        #expect(decoded.pixelWidth == 1920)
        #expect(decoded.pixelHeight == 1080)
        #expect(decoded.scale == 1)
        #expect(decoded.refreshLabel == "60 Hz")
    }
}
