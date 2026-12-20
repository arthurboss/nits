import Foundation
import Testing
@testable import NitsCore

@Suite("Brightness curve")
struct BrightnessCurveTests {
    private let curve = BrightnessCurve(softwareStart: 0.2, gammaTableSize: 256)

    @Test("Hardware spans the upper range down to the software boundary")
    func hardwareRange() {
        #expect(curve.position(forCombined: 1) == BrightnessPosition(hardware: 1, softwareFactor: 1))
        let middle = curve.position(forCombined: 0.6)
        #expect(abs(middle.hardware - 0.5) < 0.000_001)
        #expect(middle.softwareFactor == 1)
        #expect(curve.position(forCombined: 0.2) == BrightnessPosition(hardware: 0, softwareFactor: 1))
    }

    @Test("Software gamma takes over below the boundary")
    func softwareRange() {
        #expect(curve.position(forCombined: 0.1) == BrightnessPosition(hardware: 0, softwareFactor: 0.5))
        #expect(curve.position(forCombined: 0).softwareFactor == 0)
        #expect(curve.position(forCombined: 0).isBlackout)
    }

    @Test("Out-of-range and non-finite values clamp")
    func clamping() {
        #expect(curve.position(forCombined: -1) == curve.position(forCombined: 0))
        #expect(curve.position(forCombined: 2) == curve.position(forCombined: 1))
        #expect(curve.position(forCombined: .nan).hardware == curve.hardwareMinimum)
        #expect(curve.position(forCombined: .infinity).softwareFactor == 1)
    }

    @Test("Inverse mapping recovers the combined position")
    func inverseMapping() {
        for combined in [0.0, 0.05, 0.2, 0.35, 0.6, 1.0] {
            let position = curve.position(forCombined: combined)
            #expect(abs(curve.combined(hardware: position.hardware, softwareFactor: position.softwareFactor) - combined) < 0.000_001)
        }
    }

    @Test("Custom hardware floor is respected")
    func hardwareFloor() {
        let floored = BrightnessCurve(hardwareMinimum: 0.3, softwareStart: 0.25)
        #expect(floored.position(forCombined: 0.25) == BrightnessPosition(hardware: 0.3, softwareFactor: 1))
        #expect(floored.position(forCombined: 0.1).hardware == 0.3)
    }

    @Test("Gamma tables scale the baseline and reach true black")
    func gammaTables() {
        let baseline = GammaTable.linear(size: 256)
        let half = GammaTable.scaled(baseline, factor: 0.5)
        #expect(GammaTable.peak(of: half) == 0.5)
        #expect(half.count == 256)

        let black = GammaTable.scaled(baseline, factor: 0)
        #expect(GammaTable.isZero(black))
        #expect(GammaTable.peak(of: black) == 0)
    }

    @Test("Overwritten table detection compares peak and ramp")
    func overwriteDetection() {
        let baseline = GammaTable.linear(size: 256)
        let expected = GammaTable.scaled(baseline, factor: 0.5)
        #expect(!GammaTable.isOverwritten(current: expected, expected: expected))

        let warmed = expected.map { min(1, $0 * 1.15) }
        #expect(GammaTable.isOverwritten(current: warmed, expected: expected))

        let zeroed = GammaTable.zero(size: 256)
        #expect(GammaTable.isOverwritten(current: zeroed, expected: expected))
    }

    @Test("Persisted brightness clamps damaged values")
    func persistenceClamping() {
        #expect(BrightnessSetting(combined: -2).combined == 0)
        #expect(BrightnessSetting(combined: 4).combined == 1)
        #expect(BrightnessSetting(combined: .nan).combined == 0)

        let decoded = try! JSONDecoder().decode(BrightnessSetting.self, from: Data(#"{"combined": 3.5}"#.utf8))
        #expect(decoded.combined == 1)
    }
}
