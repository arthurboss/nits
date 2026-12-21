import Foundation
import Testing
@testable import NitsCore

@Suite("Brightness curve")
struct BrightnessCurveTests {
    private let builtin = BrightnessCurve(hardwareSteps: 16, gammaTableSize: 256)
    private let ddc = BrightnessCurve(hardwareSteps: 100, gammaTableSize: 256)

    private func expectPosition(
        _ position: BrightnessPosition,
        hardware: Double,
        factor: Double
    ) {
        #expect(abs(position.hardware - hardware) < 0.000_001)
        #expect(abs(position.softwareFactor - factor) < 0.000_001)
    }

    @Test("Hardware stays lit for every positive slider value")
    func hardwareStaysLit() {
        for curve in [builtin, ddc] {
            for index in 1...50 {
                let combined = Double(index) * BrightnessCurve.combinedStep
                let position = curve.position(forCombined: combined)
                #expect(position.hardware >= curve.hardwareFloor - 0.000_001)
                #expect(position.hardware > 0)
            }
        }
    }

    @Test("Hardware levels are multiples of one step")
    func hardwareGrid() {
        for curve in [builtin, ddc] {
            let steps = Double(curve.hardwareSteps)
            for index in 0...100 {
                let position = curve.position(forCombined: Double(index) / 100)
                let grid = position.hardware * steps
                #expect(abs(grid - grid.rounded()) < 0.000_001)
                #expect(position.hardware >= curve.hardwareFloor - 0.000_001)
                #expect(position.hardware <= 1)
            }
        }
    }

    @Test("Built-in 20% and 19% stay visible")
    func builtinLowEndStaysLit() {
        expectPosition(builtin.position(forCombined: 0.20), hardware: 0.25, factor: 0.80)
        expectPosition(builtin.position(forCombined: 0.19), hardware: 0.25, factor: 0.76)
        #expect(!builtin.position(forCombined: 0.20).isBlackout)
        #expect(!builtin.position(forCombined: 0.19).isBlackout)
    }

    @Test("Sixteen-step curve trims gamma between hardware levels")
    func builtinSteps() {
        expectPosition(builtin.position(forCombined: 0.20), hardware: 0.25, factor: 0.80)
        expectPosition(builtin.position(forCombined: 0.22), hardware: 0.25, factor: 0.88)
        expectPosition(builtin.position(forCombined: 0.26), hardware: 0.3125, factor: 0.832)
        expectPosition(builtin.position(forCombined: 0.94), hardware: 1, factor: 0.94)
        expectPosition(builtin.position(forCombined: 1), hardware: 1, factor: 1)
    }

    // DisplayServices returns these levels through a signed float with one ulp
    // of noise, so the values are what the app actually reads back.
    private var noisySixteenth: Double { Double(Float(bitPattern: 0x3f70_0001)) }   // 0.93750006
    private var noisyFourteenth: Double { Double(Float(bitPattern: 0x3f5f_ffff)) }  // 0.87499994

    @Test("Float noise around a hardware level snaps to that level")
    func floatNoiseSnaps() {
        #expect(noisySixteenth != 0.9375)
        #expect(noisyFourteenth != 0.875)
        #expect(builtin.combined(hardware: noisySixteenth, softwareFactor: 1) == 0.9375)
        #expect(builtin.combined(hardware: noisyFourteenth, softwareFactor: 1) == 0.875)
        #expect(builtin.snapToHardwareGrid(noisySixteenth) == 0.9375)
        #expect(builtin.snapToHardwareGrid(noisyFourteenth) == 0.875)
    }

    @Test("A noisy reading of the top level stays at 15/16")
    func noisyTopLevelDoesNotRoundUp() {
        expectPosition(builtin.position(forCombined: 0.9375), hardware: 0.9375, factor: 1)
        expectPosition(builtin.position(forCombined: noisySixteenth), hardware: 0.9375, factor: 1)
        expectPosition(builtin.position(forCombined: noisyFourteenth), hardware: 0.875, factor: 1)
        expectPosition(builtin.position(forCombined: 1), hardware: 1, factor: 1)
    }

    @Test("Keyboard levels map one-to-one and reach full brightness")
    func keyboardLevels() {
        for step in 1...16 {
            let level = Double(step) / 16
            let combined = builtin.combined(hardware: level, softwareFactor: 1)
            #expect(combined == level)
            expectPosition(builtin.position(forCombined: combined), hardware: level, factor: 1)
        }
        expectPosition(builtin.position(forCombined: 16.0 / 16), hardware: 1, factor: 1)
    }

    @Test("DDC 2% steps land exactly on 1% levels")
    func ddcSteps() {
        for index in 1...50 {
            let combined = Double(index) * BrightnessCurve.combinedStep
            let position = ddc.position(forCombined: combined)
            #expect(abs(position.hardware - combined) < 0.000_001)
            #expect(abs(position.softwareFactor - 1) < 0.000_001)
        }
    }

    @Test("Effective brightness equals the slider position")
    func productIdentity() {
        for curve in [builtin, ddc] {
            for index in 0...50 {
                let combined = Double(index) * BrightnessCurve.combinedStep
                let position = curve.position(forCombined: combined)
                #expect(abs(position.hardware * position.softwareFactor - combined) < 0.000_001)
            }
        }
    }

    @Test("Zero is software blackout with the backlight on")
    func blackoutKeepsBacklight() {
        for curve in [builtin, ddc] {
            let position = curve.position(forCombined: 0)
            expectPosition(position, hardware: curve.hardwareFloor, factor: 0)
            #expect(position.isBlackout)
        }
        expectPosition(builtin.position(forCombined: 0), hardware: 0.0625, factor: 0)
    }

    @Test("Out-of-range and non-finite values clamp")
    func clamping() {
        #expect(builtin.position(forCombined: -1) == builtin.position(forCombined: 0))
        #expect(builtin.position(forCombined: 2) == builtin.position(forCombined: 1))
        #expect(builtin.position(forCombined: 1) == BrightnessPosition(hardware: 1, softwareFactor: 1))

        let nan = builtin.position(forCombined: .nan)
        #expect(nan.hardware == builtin.hardwareFloor)
        #expect(nan.softwareFactor == 0)
        #expect(builtin.position(forCombined: .infinity).hardware == 1)
        #expect(ddc.position(forCombined: .nan).hardware == ddc.hardwareFloor)
    }

    @Test("Inverse mapping recovers the combined position")
    func inverseMapping() {
        for curve in [builtin, ddc] {
            for index in 0...50 {
                let combined = Double(index) * BrightnessCurve.combinedStep
                let position = curve.position(forCombined: combined)
                let recovered = curve.combined(
                    hardware: position.hardware,
                    softwareFactor: position.softwareFactor
                )
                #expect(abs(recovered - combined) < 0.000_001)
            }
        }
    }

    @Test("Inverse maps a pure hardware grid value to itself")
    func inverseHardwareGrid() {
        for index in 1...16 {
            let level = Double(index) / 16
            #expect(abs(builtin.combined(hardware: level, softwareFactor: 1) - level) < 0.000_001)
        }
        #expect(builtin.combined(hardware: 0, softwareFactor: 1) == 0)
        #expect(builtin.combined(hardware: 0.5, softwareFactor: 0) == 0)
        #expect(ddc.combined(hardware: 0.2, softwareFactor: 1) == 0.2)
    }

    @Test("Slider values snap to the 2% grid")
    func snapping() {
        #expect(abs(BrightnessCurve.snapToGrid(0.71) - 0.72) < 0.000_001)
        #expect(abs(BrightnessCurve.snapToGrid(0.735) - 0.74) < 0.000_001)
        #expect(abs(BrightnessCurve.snapToGrid(0.02) - 0.02) < 0.000_001)
        #expect(BrightnessCurve.snapToGrid(1) == 1)
        #expect(BrightnessCurve.snapToGrid(-1) == 0)
        #expect(BrightnessCurve.snapToGrid(2) == 1)
        #expect(BrightnessCurve.snapToGrid(.nan) == 0)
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
