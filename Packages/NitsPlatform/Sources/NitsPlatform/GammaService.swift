import CoreGraphics
import Foundation
import NitsCore

public struct GammaSnapshot: Equatable, Sendable {
    public var red: [Float]
    public var green: [Float]
    public var blue: [Float]
    public var sampleCount: Int

    public init(red: [Float], green: [Float], blue: [Float], sampleCount: Int) {
        self.red = red
        self.green = green
        self.blue = blue
        self.sampleCount = sampleCount
    }

    public static func linear(size: Int = 256) -> GammaSnapshot {
        let values = GammaTable.linear(size: size)
        return GammaSnapshot(red: values, green: values, blue: values, sampleCount: size)
    }

    public var peak: Float {
        GammaTable.peak(of: red)
    }

    public func scaled(by factor: Double) -> GammaSnapshot {
        GammaSnapshot(
            red: GammaTable.scaled(red, factor: factor),
            green: GammaTable.scaled(green, factor: factor),
            blue: GammaTable.scaled(blue, factor: factor),
            sampleCount: sampleCount
        )
    }

    public func matches(_ other: GammaSnapshot) -> Bool {
        red.count == other.red.count
            && green.count == other.green.count
            && blue.count == other.blue.count
            && zip(red, other.red).allSatisfy { abs($0 - $1) <= 0.000_1 }
            && zip(green, other.green).allSatisfy { abs($0 - $1) <= 0.000_1 }
            && zip(blue, other.blue).allSatisfy { abs($0 - $1) <= 0.000_1 }
    }
}

/// Per-display software dimming through CoreGraphics transfer tables.
///
/// The first time a display is seen its current table is captured as the
/// baseline. Every later write scales that baseline by the software factor; a
/// factor of 0 writes an all-zero table, which is true SDR black with the
/// backlight still on. The baseline is never overwritten, so reset and wake
/// reapplication always return to the panel's own ramp.
@MainActor
public final class GammaService {
    private var baselines: [CGDirectDisplayID: GammaSnapshot] = [:]
    private var factors: [CGDirectDisplayID: Double] = [:]
    private var expected: [CGDirectDisplayID: GammaSnapshot] = [:]

    public init() {}

    public func prepare(for displayID: CGDirectDisplayID, tableSize: Int = 256) {
        guard baselines[displayID] == nil else { return }
        baselines[displayID] = capture(for: displayID, tableSize: tableSize) ?? .linear(size: tableSize)
    }

    public func baseline(for displayID: CGDirectDisplayID, tableSize: Int = 256) -> GammaSnapshot {
        prepare(for: displayID, tableSize: tableSize)
        return baselines[displayID] ?? .linear(size: tableSize)
    }

    @discardableResult
    public func apply(factor: Double, for displayID: CGDirectDisplayID) -> Bool {
        let clamped = BrightnessCurve.clamp(factor)
        let table = baseline(for: displayID).scaled(by: clamped)
        guard write(table, to: displayID) else { return false }
        factors[displayID] = clamped
        expected[displayID] = table
        return true
    }

    public func reapply(for displayID: CGDirectDisplayID) {
        guard let factor = factors[displayID] else { return }
        _ = apply(factor: factor, for: displayID)
    }

    public func reapplyAll() {
        for displayID in factors.keys {
            reapply(for: displayID)
        }
    }

    @discardableResult
    public func reset(for displayID: CGDirectDisplayID) -> Bool {
        let table = baseline(for: displayID)
        guard write(table, to: displayID) else { return false }
        factors[displayID] = 1
        expected[displayID] = table
        return true
    }

    public func resetAll() {
        for displayID in Set(baselines.keys).union(factors.keys) {
            _ = reset(for: displayID)
        }
        expected.removeAll()
    }

    /// Display IDs are reused after a reconnect. Drop the old panel's baseline
    /// when the display behind an ID changes.
    public func invalidate(for displayID: CGDirectDisplayID) {
        baselines.removeValue(forKey: displayID)
        factors.removeValue(forKey: displayID)
        expected.removeValue(forKey: displayID)
    }

    public func currentSnapshot(for displayID: CGDirectDisplayID, tableSize: Int = 256) -> GammaSnapshot? {
        capture(for: displayID, tableSize: tableSize)
    }

    /// Night Shift, f.lux, or a color profile switch replaced our table.
    public func isOverwritten(for displayID: CGDirectDisplayID) -> Bool {
        guard let expected = expected[displayID],
              let current = capture(for: displayID, tableSize: expected.red.count)
        else { return false }
        return GammaTable.isOverwritten(current: current.red, expected: expected.red)
    }

    public func expectedTable(for displayID: CGDirectDisplayID) -> GammaSnapshot? {
        expected[displayID]
    }

    public func softwareFactor(for displayID: CGDirectDisplayID) -> Double? {
        factors[displayID]
    }

    // MARK: - CoreGraphics

    private func capture(for displayID: CGDirectDisplayID, tableSize: Int) -> GammaSnapshot? {
        let size = max(2, tableSize)
        var red = [CGGammaValue](repeating: 0, count: size)
        var green = [CGGammaValue](repeating: 0, count: size)
        var blue = [CGGammaValue](repeating: 0, count: size)
        var sampleCount: UInt32 = 0
        let error = CGGetDisplayTransferByTable(
            displayID,
            UInt32(size),
            &red,
            &green,
            &blue,
            &sampleCount
        )
        guard error == .success, sampleCount >= 2 else { return nil }
        let count = Int(sampleCount)
        return GammaSnapshot(
            red: Array(red.prefix(count)),
            green: Array(green.prefix(count)),
            blue: Array(blue.prefix(count)),
            sampleCount: count
        )
    }

    private func write(_ table: GammaSnapshot, to displayID: CGDirectDisplayID) -> Bool {
        var red = table.red
        var green = table.green
        var blue = table.blue
        let error = CGSetDisplayTransferByTable(
            displayID,
            UInt32(table.red.count),
            &red,
            &green,
            &blue
        )
        return error == .success
    }
}
