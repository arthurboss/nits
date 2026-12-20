import Foundation

/// Base-block E-EDID data used to pair an external display with its DDC channel.
public struct EDIDDescriptor: Equatable, Sendable {
    public var manufacturerID: String
    /// The 16-bit manufacturer code as CoreGraphics reports it as the vendor number.
    public var vendor: UInt32
    public var model: UInt32
    public var serial: UInt32
    public var serialString: String?
    public var productName: String?

    public init(
        manufacturerID: String,
        vendor: UInt32,
        model: UInt32,
        serial: UInt32,
        serialString: String? = nil,
        productName: String? = nil
    ) {
        self.manufacturerID = manufacturerID
        self.vendor = vendor
        self.model = model
        self.serial = serial
        self.serialString = serialString
        self.productName = productName
    }
}

public enum EDIDParser {
    public static let blockLength = 128

    public static func parse(_ bytes: [UInt8]) -> EDIDDescriptor? {
        guard bytes.count >= blockLength else { return nil }
        let block = Array(bytes.prefix(blockLength))
        let header: [UInt8] = [0x00, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x00]
        guard Array(block[0..<8]) == header else { return nil }
        guard block.reduce(0, &+) == 0 else { return nil }

        let packed = (UInt16(block[8]) << 8) | UInt16(block[9])
        func letter(shift: UInt16) -> Character {
            let bits = UInt8(max(1, (packed >> shift) & 0x1F))
            return Character(UnicodeScalar(UInt8(ascii: "A") + bits - 1))
        }
        let manufacturer = String([letter(shift: 10), letter(shift: 5), letter(shift: 0)])

        let model = UInt32(block[10]) | (UInt32(block[11]) << 8)
        let serial = UInt32(block[12])
            | (UInt32(block[13]) << 8)
            | (UInt32(block[14]) << 16)
            | (UInt32(block[15]) << 24)

        return EDIDDescriptor(
            manufacturerID: manufacturer,
            vendor: UInt32(packed),
            model: model,
            serial: serial,
            serialString: descriptorString(block, tag: 0xFF),
            productName: descriptorString(block, tag: 0xFC)
        )
    }

    private static func descriptorString(_ block: [UInt8], tag: UInt8) -> String? {
        for offset in stride(from: 54, through: 108, by: 18) {
            guard block[offset] == 0,
                  block[offset + 1] == 0,
                  block[offset + 2] == 0,
                  block[offset + 3] == tag
            else { continue }

            var bytes: [UInt8] = []
            for index in 5..<18 {
                let value = block[offset + index]
                if value == 0x0A || value == 0x00 { break }
                bytes.append(value)
            }
            while bytes.last == 0x20 { bytes.removeLast() }
            guard !bytes.isEmpty else { continue }
            return String(decoding: bytes, as: UTF8.self)
        }
        return nil
    }
}
