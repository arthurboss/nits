import Foundation

/// DDC/CI VCP feature codes used by Nits.
public enum DDCVCP: UInt8, CaseIterable, Sendable {
    case brightness = 0x10
    case contrast = 0x12
    case volume = 0x62
    case panelPower = 0xD6
}

/// Panel power values for VCP 0xD6. Displays that support the code accept
/// 4 (off) and 1 (on); anything else is vendor specific.
public enum DDCPanelPowerValue: UInt16, Sendable {
    case on = 1
    case off = 4
}

public struct DDCReading: Equatable, Sendable {
    public let vcp: UInt8
    public let current: UInt16
    public let maximum: UInt16

    public init(vcp: UInt8, current: UInt16, maximum: UInt16) {
        self.vcp = vcp
        self.current = current
        self.maximum = maximum
    }

    /// Current value as a 0...1 fraction, or nil when the display reports no range.
    public var fraction: Double? {
        guard maximum > 0 else { return nil }
        return Double(current) / Double(maximum)
    }
}

public enum DDCReply: Equatable, Sendable {
    case reading(DDCReading)
    case unsupported
    case invalid
}

/// Wire format for DDC/CI over I2C.
///
/// The host is 0x6E and the display side is 0x51; `IOAVServiceWriteI2C` sends
/// the payload to chip 0x37 with data address 0x51. Replies arrive from 0x6E
/// and carry a 0x50-seeded checksum over all preceding bytes.
public enum DDCProtocol {
    public static let hostAddress: UInt8 = 0x6E
    public static let displayAddress: UInt8 = 0x51
    public static let displayChipAddress: UInt32 = 0x37
    public static let edidChipAddress: UInt32 = 0x50
    public static let responseSourceAddress: UInt8 = 0x6E
    public static let replyChecksumSeed: UInt8 = 0x50
    public static let replyLength = 11
    /// Assumed range when a monitor accepts writes but does not answer a VCP read.
    public static let fallbackMaximum: UInt16 = 100

    public enum Timing {
        /// Wait before each copy of a write packet.
        public static let writeWaitMicroseconds: UInt32 = 10_000
        /// Every packet goes out twice; some monitors only act on the second copy.
        public static let writeCycles = 2
        /// Retries after a failed write or read.
        public static let retries = 4
        public static let retryWaitMicroseconds: UInt32 = 20_000
        /// Wait between a Get VCP request and reading the reply.
        public static let readWaitMicroseconds: UInt32 = 50_000
    }

    /// XOR checksum used by both directions.
    public static func checksum(_ bytes: [UInt8], seed: UInt8) -> UInt8 {
        bytes.reduce(seed) { $0 ^ $1 }
    }

    /// Set VCP Feature: [0x84, 0x03, code, valueHi, valueLo, checksum].
    public static func writeRequest(vcp: DDCVCP, value: UInt16) -> [UInt8] {
        let payload: [UInt8] = [
            0x84,
            0x03,
            vcp.rawValue,
            UInt8((value >> 8) & 0xFF),
            UInt8(value & 0xFF),
        ]
        let seed = hostAddress ^ displayAddress
        return payload + [checksum(payload, seed: seed)]
    }

    /// Get VCP Feature: [0x82, 0x01, code, checksum].
    public static func readRequest(vcp: DDCVCP) -> [UInt8] {
        let payload: [UInt8] = [0x82, 0x01, vcp.rawValue]
        let seed = hostAddress ^ displayAddress
        return payload + [checksum(payload, seed: seed)]
    }

    /// Parses a Get VCP Feature Reply:
    /// [0x6E, 0x88, 0x02, result, code, type, maxHi, maxLo, curHi, curLo, checksum].
    public static func parseReply(_ bytes: [UInt8], expecting vcp: DDCVCP) -> DDCReply {
        guard bytes.count >= replyLength else { return .invalid }
        let reply = Array(bytes.prefix(replyLength))
        guard reply[0] == responseSourceAddress,
              reply[1] == 0x88 || reply[1] == displayAddress,
              reply[2] == 0x02,
              reply[4] == vcp.rawValue
        else {
            return .invalid
        }
        let expected = checksum(Array(reply[0...9]), seed: replyChecksumSeed)
        guard expected == reply[10] else { return .invalid }

        switch reply[3] {
        case 0x00:
            let maximum = (UInt16(reply[6]) << 8) | UInt16(reply[7])
            let current = (UInt16(reply[8]) << 8) | UInt16(reply[9])
            return .reading(DDCReading(vcp: vcp.rawValue, current: current, maximum: maximum))
        case 0x01:
            return .unsupported
        default:
            return .invalid
        }
    }
}

/// Converts between a 0...1 level and a DDC feature value.
public enum DDCScale {
    public static func value(level: Double, maximum: UInt16) -> UInt16 {
        guard maximum > 0 else { return 0 }
        let clamped = BrightnessCurve.clamp(level)
        return UInt16((Double(maximum) * clamped).rounded())
    }

    public static func level(value: UInt16, maximum: UInt16) -> Double {
        guard maximum > 0 else { return 0 }
        return BrightnessCurve.clamp(Double(value) / Double(maximum))
    }
}
