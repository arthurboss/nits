import CoreGraphics
import Darwin
import Foundation
import NitsCore

/// One entry from WindowServer's private CGS mode table.
public struct CGSDisplayMode: Hashable, Sendable {
    /// Matches `CGDisplayMode`'s `ioDisplayModeID`; pass to `CGSConfigureDisplayMode`.
    public let modeNumber: Int32
    public let flags: UInt32
    /// Logical (point) size.
    public let width: Int
    public let height: Int
    public let depth: Int
    public let refreshRate: Double
    /// Backing scale. `2.0` is a HiDPI mode.
    public let density: Double

    /// Bit set on modes macOS refuses for the desktop GUI.
    public static let unusableFlag: UInt32 = 0x4000_0000

    public var isUsable: Bool { flags & Self.unusableFlag == 0 }
    public var isHiDPI: Bool { density >= 1.5 }
    public var pixelWidth: Int { Int((Double(width) * density).rounded()) }
    public var pixelHeight: Int { Int((Double(height) * density).rounded()) }

    public var descriptor: ModeDescriptor {
        ModeDescriptor(
            ioDisplayModeID: modeNumber,
            width: width,
            height: height,
            pixelWidth: pixelWidth,
            pixelHeight: pixelHeight,
            refreshRate: refreshRate
        )
    }
}

/// Byte offsets in `CGSDisplayModeDescription` (212 bytes). Layout verified
/// against displayplacer and Crisp, which agree with live macOS 26/27 values.
enum CGSModeDescriptionLayout {
    static let modeNumber = 0
    static let flags = 4
    static let width = 8
    static let height = 12
    static let depth = 16
    static let refreshRate = 190
    static let density = 208
    static let length = 212
}

/// The private CGS mode table and mode-switching call.
public enum SkyLightAPI {
    public static var isAvailable: Bool {
        numberOfModesFunction != nil && descriptionFunction != nil
    }

    public static func modes(for displayID: CGDirectDisplayID) -> [CGSDisplayMode] {
        guard let numberOfModesFunction, let descriptionFunction else { return [] }
        var count: Int32 = 0
        guard numberOfModesFunction(displayID, &count) == .success, count > 0 else { return [] }

        var modes: [CGSDisplayMode] = []
        modes.reserveCapacity(Int(count))
        for index in 0..<count {
            var buffer = [UInt8](repeating: 0, count: CGSModeDescriptionLayout.length)
            let error: CGError = buffer.withUnsafeMutableBytes { raw in
                guard let base = raw.baseAddress else { return CGError.failure }
                return descriptionFunction(displayID, index, base, Int32(CGSModeDescriptionLayout.length))
            }
            guard error == .success, let mode = decodeModeDescription(buffer) else { continue }
            modes.append(mode)
        }
        return modes
    }

    /// HiDPI modes WindowServer carries but `CGDisplayCopyAllDisplayModes`
    /// omits, usually the panel-native scaled resolutions. When `nativeAspect`
    /// is supplied, off-aspect entries (which render pillar-boxed) are dropped.
    public static func hiddenHiDPIModes(
        for displayID: CGDirectDisplayID,
        nativeAspect: Double? = nil
    ) -> [CGSDisplayMode] {
        modes(for: displayID).filter { mode in
            guard mode.isUsable, mode.isHiDPI else { return false }
            if let nativeAspect, nativeAspect > 0, mode.height > 0 {
                let aspect = Double(mode.width) / Double(mode.height)
                if abs(aspect - nativeAspect) / nativeAspect >= 0.02 { return false }
            }
            return true
        }
    }

    /// Applies a raw mode number inside an existing display configuration
    /// transaction. The first argument must be the config token from
    /// `CGBeginDisplayConfiguration`, not a display connection ID.
    public static func configureMode(
        displayID: CGDirectDisplayID,
        modeNumber: Int32,
        config: CGDisplayConfigRef
    ) -> CGError? {
        configureModeFunction?(config, displayID, modeNumber)
    }

    static func decodeModeDescription(_ bytes: [UInt8]) -> CGSDisplayMode? {
        guard bytes.count >= CGSModeDescriptionLayout.length else { return nil }
        return bytes.withUnsafeBytes { raw -> CGSDisplayMode? in
            guard raw.baseAddress != nil else { return nil }
            let modeNumber = raw.loadUnaligned(
                fromByteOffset: CGSModeDescriptionLayout.modeNumber,
                as: UInt32.self
            )
            let flags = raw.loadUnaligned(
                fromByteOffset: CGSModeDescriptionLayout.flags,
                as: UInt32.self
            )
            let width = raw.loadUnaligned(
                fromByteOffset: CGSModeDescriptionLayout.width,
                as: UInt32.self
            )
            let height = raw.loadUnaligned(
                fromByteOffset: CGSModeDescriptionLayout.height,
                as: UInt32.self
            )
            let depth = raw.loadUnaligned(
                fromByteOffset: CGSModeDescriptionLayout.depth,
                as: UInt32.self
            )
            let frequency = raw.loadUnaligned(
                fromByteOffset: CGSModeDescriptionLayout.refreshRate,
                as: UInt16.self
            )
            let density = raw.loadUnaligned(
                fromByteOffset: CGSModeDescriptionLayout.density,
                as: Float.self
            )
            guard width > 0, height > 0, density.isFinite, density > 0 else { return nil }
            return CGSDisplayMode(
                modeNumber: Int32(bitPattern: modeNumber),
                flags: flags,
                width: Int(width),
                height: Int(height),
                depth: Int(depth),
                refreshRate: Double(frequency),
                density: Double(density)
            )
        }
    }

    private typealias NumberOfModesFunction = @convention(c) (
        CGDirectDisplayID,
        UnsafeMutablePointer<Int32>
    ) -> CGError

    private typealias DescriptionFunction = @convention(c) (
        CGDirectDisplayID,
        Int32,
        UnsafeMutableRawPointer,
        Int32
    ) -> CGError

    private typealias ConfigureFunction = @convention(c) (
        CGDisplayConfigRef,
        CGDirectDisplayID,
        Int32
    ) -> CGError

    private static let numberOfModesFunction: NumberOfModesFunction? = SkyLightLibrary.function([
        "CGSGetNumberOfDisplayModes",
        "SLSGetNumberOfDisplayModes"
    ])

    private static let descriptionFunction: DescriptionFunction? = SkyLightLibrary.function([
        "CGSGetDisplayModeDescriptionOfLength",
        "SLSGetDisplayModeDescriptionOfLength"
    ])

    private static let configureModeFunction: ConfigureFunction? = SkyLightLibrary.function([
        "CGSConfigureDisplayMode",
        "SLSConfigureDisplayMode"
    ])
}
