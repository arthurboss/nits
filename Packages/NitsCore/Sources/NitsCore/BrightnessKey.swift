import Foundation

/// Direction of a keyboard brightness step.
public enum BrightnessKeyDirection: Sendable, Equatable {
    case up
    case down
}

public enum BrightnessKeyPhase: Sendable, Equatable {
    case keyDown
    case keyUp
}

/// A decoded brightness-key event.
public struct BrightnessKeyEvent: Sendable, Equatable {
    public let direction: BrightnessKeyDirection
    public let phase: BrightnessKeyPhase
    public let isRepeat: Bool

    public init(direction: BrightnessKeyDirection, phase: BrightnessKeyPhase, isRepeat: Bool) {
        self.direction = direction
        self.phase = phase
        self.isRepeat = isRepeat
    }
}

/// Decodes the two shapes macOS uses for the brightness keys.
///
/// Physical presses arrive as `NX_SYSDEFINED` events whose `data1` packs the
/// key type, phase, and repeat flag. Synthetic presses from System Events or
/// `CGEvent.post` arrive as regular `.keyDown` events with key codes 144/145.
/// Both must be recognised so an event tap handles whatever the system sends.
public enum BrightnessKeyDecoder {
    /// `NSEvent.subtype` for auxiliary-control (brightness, volume, media) keys.
    public static let systemDefinedSubtype: Int16 = 8

    private static let brightnessUpKeyType = 2
    private static let brightnessDownKeyType = 3
    private static let keyDownMarker: Int = 0x0A00
    private static let keyUpMarker: Int = 0x0B00
    private static let repeatFlag: Int = 0x1

    public static let brightnessUpKeyCode: UInt16 = 144
    public static let brightnessDownKeyCode: UInt16 = 145

    /// Decodes a system-defined media-key event's `data1`.
    ///
    /// Layout: `keyType = (data1 >> 16) & 0xffff`, phase in bits 8...15
    /// (`0x0A00` down, `0x0B00` up), repeat in bit 0.
    public static func systemDefinedEvent(data1: Int) -> BrightnessKeyEvent? {
        guard let direction = direction(forKeyType: (data1 >> 16) & 0xffff) else {
            return nil
        }

        let phase: BrightnessKeyPhase
        switch data1 & 0xFF00 {
        case keyDownMarker: phase = .keyDown
        case keyUpMarker: phase = .keyUp
        default: return nil
        }

        return BrightnessKeyEvent(
            direction: direction,
            phase: phase,
            isRepeat: data1 & repeatFlag != 0
        )
    }

    /// Decodes a regular key-down event carrying a brightness key code.
    public static func keyDown(keyCode: UInt16, isRepeat: Bool) -> BrightnessKeyEvent? {
        let direction: BrightnessKeyDirection
        switch keyCode {
        case brightnessUpKeyCode: direction = .up
        case brightnessDownKeyCode: direction = .down
        default: return nil
        }
        return BrightnessKeyEvent(direction: direction, phase: .keyDown, isRepeat: isRepeat)
    }

    private static func direction(forKeyType keyType: Int) -> BrightnessKeyDirection? {
        switch keyType {
        case brightnessUpKeyType: .up
        case brightnessDownKeyType: .down
        default: nil
        }
    }
}

/// Moves a combined brightness value by exactly one 2% slider step.
///
/// The step is taken from the current value, not from the nearest grid line, so
/// an off-grid value adopted from the panel still moves by one visible step:
/// 0.6875 goes up to 0.70 and down to 0.68. Values that sit on the grid move to
/// the next grid line. The result is always clamped to 0...1, where 0 is the
/// existing software blackout.
public enum BrightnessKeyStepper {
    private static let gridTolerance = 1e-6

    public static func next(
        from combined: Double,
        direction: BrightnessKeyDirection,
        step: Double = BrightnessCurve.combinedStep
    ) -> Double {
        guard step > 0 else { return BrightnessCurve.clamp(combined) }
        let steps = max(1, Int((1 / step).rounded()))
        let scaled = BrightnessCurve.clamp(combined) / step

        let index: Int
        switch direction {
        case .up:
            index = Int((scaled + gridTolerance).rounded(.down)) + 1
        case .down:
            index = Int((scaled - gridTolerance).rounded(.up)) - 1
        }

        let clamped = min(steps, max(0, index))
        return BrightnessCurve.clamp(Double(clamped) * step)
    }
}
