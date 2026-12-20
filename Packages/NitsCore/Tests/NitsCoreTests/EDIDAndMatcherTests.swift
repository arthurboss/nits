import Testing
@testable import NitsCore

@Suite("EDID parsing and DDC matching")
struct EDIDAndMatcherTests {
    private func edid(
        vendorBits: UInt16 = 0x10AC,
        model: UInt16 = 0xD066,
        serial: UInt32 = 1234,
        serialString: String? = "ABC123",
        productName: String? = "Nits Test"
    ) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: 128)
        bytes[0...7] = [0x00, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x00]
        bytes[8] = UInt8(vendorBits >> 8)
        bytes[9] = UInt8(vendorBits & 0xFF)
        bytes[10] = UInt8(model & 0xFF)
        bytes[11] = UInt8(model >> 8)
        bytes[12] = UInt8(serial & 0xFF)
        bytes[13] = UInt8((serial >> 8) & 0xFF)
        bytes[14] = UInt8((serial >> 16) & 0xFF)
        bytes[15] = UInt8((serial >> 24) & 0xFF)

        func writeDescriptor(offset: Int, tag: UInt8, text: String) {
            bytes[offset + 3] = tag
            let encoded = Array(text.utf8.prefix(13))
            for (index, byte) in encoded.enumerated() {
                bytes[offset + 5 + index] = byte
            }
            bytes[offset + 5 + encoded.count] = 0x0A
        }
        if let serialString { writeDescriptor(offset: 54, tag: 0xFF, text: serialString) }
        if let productName { writeDescriptor(offset: 72, tag: 0xFC, text: productName) }

        bytes[127] = 0
        let sum = bytes.reduce(0, &+)
        bytes[127] = UInt8(truncatingIfNeeded: 0 &- Int(sum))
        return bytes
    }

    @Test("Parses vendor, model, serial, and descriptor strings")
    func parseEDID() {
        guard let parsed = EDIDParser.parse(edid()) else {
            Issue.record("Expected a parsed EDID")
            return
        }
        #expect(parsed.vendor == 0x10AC)
        #expect(parsed.manufacturerID == "DEL")
        #expect(parsed.model == 0xD066)
        #expect(parsed.serial == 1234)
        #expect(parsed.serialString == "ABC123")
        #expect(parsed.productName == "Nits Test")
    }

    @Test("Rejects a bad header or checksum")
    func rejectsInvalidEDID() {
        var badHeader = edid()
        badHeader[1] = 0x00
        #expect(EDIDParser.parse(badHeader) == nil)

        var badChecksum = edid()
        badChecksum[127] = UInt8(truncatingIfNeeded: Int(badChecksum[127]) &+ 1)
        #expect(EDIDParser.parse(badChecksum) == nil)
        #expect(EDIDParser.parse([0x00]) == nil)
    }

    @Test("Matches by serial string before numeric serial")
    func matchesSerialString() {
        let channel = DDCChannelIdentity(vendor: 0x10AC, model: 0xD066, serial: 99, serialString: "abc123")
        let display = DDCChannelIdentity(vendor: 0x10AC, model: 0xD066, serial: 0, serialString: "ABC123")
        #expect(DDCChannelMatcher.match(channels: [channel], displays: [display]) == [0])
    }

    @Test("Falls back to model and then traversal order")
    func fallbackOrder() {
        let channel = DDCChannelIdentity(vendor: 0x10AC, model: 0xD066, serial: 0)
        let matching = DDCChannelIdentity(vendor: 0x10AC, model: 0xD066, serial: 7)
        let other = DDCChannelIdentity(vendor: 0x1E6D, model: 0x0001, serial: 0)
        #expect(DDCChannelMatcher.match(channels: [channel], displays: [matching]) == [0])

        let first = DDCChannelIdentity(vendor: 0x10AC, model: 0xD066, serial: 0)
        let second = DDCChannelIdentity(vendor: 0x1E6D, model: 0x0001, serial: 0)
        #expect(DDCChannelMatcher.match(channels: [first, second], displays: [second, first]) == [1, 0])
    }

    @Test("A channel is never assigned twice")
    func uniqueChannels() {
        let channel = DDCChannelIdentity(vendor: 0x10AC, model: 0xD066, serial: 0)
        let first = DDCChannelIdentity(vendor: 0x10AC, model: 0xD066, serial: 1)
        let second = DDCChannelIdentity(vendor: 0x10AC, model: 0xD066, serial: 2)
        #expect(DDCChannelMatcher.match(channels: [channel], displays: [first, second]) == [0, nil])
    }
}
