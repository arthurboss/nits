import NitsCore
import Testing
@testable import NitsPlatform

@Suite("Display mode catalog")
struct DisplayModeCatalogTests {
    private func cgs(
        modeNumber: Int32,
        width: Int = 1920,
        height: Int = 1080,
        density: Double = 2,
        hz: Double = 60,
        flags: UInt32 = 0
    ) -> CGSDisplayMode {
        CGSDisplayMode(
            modeNumber: modeNumber,
            flags: flags,
            width: width,
            height: height,
            depth: 32,
            refreshRate: hz,
            density: density
        )
    }

    private func mode(
        id: Int32 = 0,
        width: Int = 1920,
        height: Int = 1080,
        pixelWidth: Int = 3840,
        pixelHeight: Int = 2160,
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

    @Test("A hidden HiDPI mode is found from geometry when the saved id is stale")
    func hiddenModeByGeometry() throws {
        let lowDPI = cgs(modeNumber: 1, density: 1)
        let hidden = cgs(modeNumber: 42)
        let match = try #require(DisplayModeCatalog.cgsMode(for: mode(id: 7), in: [lowDPI, hidden]))
        #expect(match == hidden)
    }

    @Test("A live mode id wins over another mode with the same geometry")
    func exactIDWins() throws {
        let other = cgs(modeNumber: 1)
        let exact = cgs(modeNumber: 9)
        let match = try #require(DisplayModeCatalog.cgsMode(for: mode(id: 9), in: [other, exact]))
        #expect(match == exact)
    }

    @Test("Modes macOS refuses for the desktop are never matched")
    func unusableModeIsSkipped() {
        let unusable = cgs(modeNumber: 42, flags: CGSDisplayMode.unusableFlag)
        #expect(DisplayModeCatalog.cgsMode(for: mode(id: 7), in: [unusable]) == nil)
    }

    @Test("WindowServer's desktop-valid flags are not mistaken for unusable")
    func desktopFlagsAreUsable() {
        // Hidden HiDPI entries observed on macOS 26 carry 0x200001 (valid plus
        // a mirroring flag), not the 0x40000000 "unusable" bit.
        let desktop = cgs(modeNumber: 42, flags: 0x0020_0001)
        #expect(desktop.isUsable)
        #expect(DisplayModeCatalog.cgsMode(for: mode(id: 42), in: [desktop]) == desktop)
    }

    @Test("A lower refresh rate is not a fallback")
    func refreshMustFit() {
        let thirty = cgs(modeNumber: 42, hz: 30)
        #expect(DisplayModeCatalog.cgsMode(for: mode(id: 7, hz: 60), in: [thirty]) == nil)
    }

    @Test("A different resolution is never a match")
    func geometryMustMatch() {
        let smaller = cgs(modeNumber: 42, width: 1280, height: 720)
        #expect(DisplayModeCatalog.cgsMode(for: mode(id: 7), in: [smaller]) == nil)
    }
}
