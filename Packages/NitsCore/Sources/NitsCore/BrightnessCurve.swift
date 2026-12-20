import Foundation

/// Maps the single user-facing brightness slider onto a hardware level and a
/// software (gamma) factor.
///
/// Above `softwareStart` the hardware does all of the work; at `softwareStart`
/// the hardware sits at its floor and below that only the gamma table dims. At
/// combined 0 the software factor is 0, which callers turn into an all-zero
/// transfer table (true SDR black, backlight still on).
public struct BrightnessCurve: Equatable, Sendable {
    /// Lowest hardware level used while software dimming takes over.
    public var hardwareMinimum: Double
    /// Combined position where the hardware reaches `hardwareMinimum`.
    public var softwareStart: Double
    /// Number of entries in the gamma tables handed to CoreGraphics.
    public var gammaTableSize: Int

    public init(
        hardwareMinimum: Double = 0,
        softwareStart: Double = 0.2,
        gammaTableSize: Int = 256
    ) {
        self.hardwareMinimum = Self.clamp(hardwareMinimum)
        self.softwareStart = Self.clamp(softwareStart, range: 0.01...1)
        self.gammaTableSize = max(2, gammaTableSize)
    }

    public func position(forCombined value: Double) -> BrightnessPosition {
        let combined = Self.clamp(value)
        guard combined < softwareStart else {
            let span = 1 - softwareStart
            let progress = span > 0 ? (combined - softwareStart) / span : 1
            let hardware = hardwareMinimum + (1 - hardwareMinimum) * progress
            return BrightnessPosition(hardware: Self.clamp(hardware), softwareFactor: 1)
        }
        let factor = softwareStart > 0 ? combined / softwareStart : 1
        return BrightnessPosition(
            hardware: Self.clamp(hardwareMinimum),
            softwareFactor: Self.clamp(factor)
        )
    }

    /// Inverse of `position(forCombined:)`, used when adopting the brightness a
    /// display reports at launch or after a reconnect.
    public func combined(hardware: Double, softwareFactor: Double) -> Double {
        let factor = Self.clamp(softwareFactor)
        if factor < 1 {
            return Self.clamp(factor * softwareStart)
        }
        let headroom = 1 - hardwareMinimum
        guard headroom > 0 else { return 1 }
        let progress = Self.clamp((Self.clamp(hardware) - hardwareMinimum) / headroom)
        return Self.clamp(softwareStart + progress * (1 - softwareStart))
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
