import Foundation

/// Maps the single user-facing brightness slider onto a hardware level and a
/// software (gamma) factor.
///
/// The slider's effective luminance is `hardware * softwareFactor`. Hardware is
/// quantized to `hardwareSteps` levels (16 for the built-in panel through
/// DisplayServices, 100 for DDC). The curve snaps each combined value up to the
/// next hardware level and trims the gamma table down to the requested value,
/// so the slider stays smooth between hardware steps. The lowest hardware level
/// is the dimmest lit level, never zero: at combined 0 the hardware stays at
/// `1 / hardwareSteps` and the software factor is 0, which callers turn into an
/// all-zero transfer table (true SDR black, backlight still on).
public struct BrightnessCurve: Equatable, Sendable {
    /// Number of discrete hardware brightness levels. DisplayServices exposes 16
    /// on the built-in panel; DDC accepts whole percentages (100 levels).
    public var hardwareSteps: Int
    /// Number of entries in the gamma tables handed to CoreGraphics.
    public var gammaTableSize: Int

    /// Slider grid. Every user-facing change lands on a 2% step.
    public static let combinedStep: Double = 0.02

    /// Values that sit on a grid line can come back slightly off because of
    /// binary rounding (`0.02 * 100`) or because DisplayServices reports a
    /// level through a signed 32-bit float with noise of one unit in the last
    /// place (`0.9375` reads back as `0.93750006`). Treat anything this close
    /// to a grid line as being on it.
    private static let gridTolerance: Double = 0.000_001

    public init(hardwareSteps: Int = 16, gammaTableSize: Int = 256) {
        self.hardwareSteps = max(1, hardwareSteps)
        self.gammaTableSize = max(2, gammaTableSize)
    }

    /// Lowest hardware level that keeps the panel lit.
    public var hardwareFloor: Double { 1 / Double(hardwareSteps) }

    public func position(forCombined value: Double) -> BrightnessPosition {
        // Snap first so a noisy reading of a grid level is treated as that
        // level rather than rounding up to the next one.
        let combined = snapToHardwareGrid(value)
        let steps = Double(hardwareSteps)
        let gridPosition = (combined * steps - Self.gridTolerance).rounded(.up)
        let level = Self.clamp(gridPosition / steps, range: hardwareFloor...1)
        let factor = level > 0 ? Self.clamp(combined / level) : 0
        return BrightnessPosition(hardware: level, softwareFactor: factor)
    }

    /// Inverse of `position(forCombined:)`, used when adopting the brightness a
    /// display reports at launch or after a reconnect. Hardware readings carry
    /// float noise, so they are snapped to the grid before multiplying.
    public func combined(hardware: Double, softwareFactor: Double) -> Double {
        Self.clamp(snapToHardwareGrid(hardware) * Self.clamp(softwareFactor))
    }

    /// Snaps a value within `gridTolerance` of a hardware level to that level.
    /// Readings such as `0.93750006` become `0.9375`; values between levels are
    /// returned unchanged.
    public func snapToHardwareGrid(_ value: Double) -> Double {
        let clamped = Self.clamp(value)
        let steps = Double(hardwareSteps)
        let scaled = clamped * steps
        let nearest = scaled.rounded()
        guard abs(scaled - nearest) <= Self.gridTolerance * steps else { return clamped }
        return nearest / steps
    }

    /// Snaps a combined value to the 2% slider grid.
    public static func snapToGrid(_ value: Double) -> Double {
        let steps = clamp(value) / combinedStep
        return clamp((steps + gridTolerance).rounded() * combinedStep)
    }

    public static func clamp(_ value: Double, range: ClosedRange<Double> = 0...1) -> Double {
        guard !value.isNaN else { return range.lowerBound }
        return min(range.upperBound, max(range.lowerBound, value))
    }
}

public struct BrightnessPosition: Equatable, Sendable {
    /// 0...1 value for DisplayServices or the DDC backlight.
    public let hardware: Double
    /// 0...1 factor multiplied into the display's baseline gamma table.
    public let softwareFactor: Double

    public var isBlackout: Bool { softwareFactor <= 0 }
}

public enum GammaTable {
    public static func zero(size: Int) -> [Float] {
        [Float](repeating: 0, count: max(2, size))
    }

    public static func linear(size: Int) -> [Float] {
        let count = max(2, size)
        return (0..<count).map { Float($0) / Float(count - 1) }
    }

    /// Scales a captured baseline table by the software factor. A factor of 0
    /// produces an all-zero table, so the panel emits no SDR light at all.
    public static func scaled(_ baseline: [Float], factor: Double) -> [Float] {
        guard factor > 0 else { return baseline.map { _ in 0 } }
        let scale = Float(BrightnessCurve.clamp(factor))
        return baseline.map { entry in
            min(1, max(0, entry * scale))
        }
    }

    public static func peak(of table: [Float]) -> Float {
        table.max() ?? 0
    }

    public static func isZero(_ table: [Float], tolerance: Float = 0.000_1) -> Bool {
        table.allSatisfy { abs($0) <= tolerance }
    }

    /// Detects an external writer (Night Shift, f.lux, a color profile switch)
    /// that replaced the table we set. Peak comparison is the primary signal;
    /// point samples guard against a table with the same peak but a different
    /// ramp.
    public static func isOverwritten(
        current: [Float],
        expected: [Float],
        peakTolerance: Float = 0.02,
        pointTolerance: Float = 0.08
    ) -> Bool {
        guard !current.isEmpty, !expected.isEmpty else { return false }
        if abs(peak(of: current) - peak(of: expected)) > peakTolerance { return true }
        let count = min(current.count, expected.count)
        for index in 0..<count where abs(current[index] - expected[index]) > pointTolerance {
            return true
        }
        return false
    }
}

/// Persisted per-display brightness. Decoding sanitizes the value so a damaged
/// or hand-edited store cannot drive a display outside 0...1.
public struct BrightnessSetting: Codable, Equatable, Sendable {
    public var combined: Double

    public init(combined: Double) {
        self.combined = Self.clamp(combined)
    }

    private enum CodingKeys: String, CodingKey {
        case combined
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(combined: try container.decode(Double.self, forKey: .combined))
    }

    public static func clamp(_ value: Double) -> Double {
        BrightnessCurve.clamp(value)
    }
}
