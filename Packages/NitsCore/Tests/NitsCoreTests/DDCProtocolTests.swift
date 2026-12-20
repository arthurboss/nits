import Testing
@testable import NitsCore

@Suite("DDC protocol")
struct DDCProtocolTests {
    @Test("Set VCP packet matches the DDC/CI framing")
    func writePacket() {
        let packet = DDCProtocol.writeRequest(vcp: .brightness, value: 100)
        #expect(packet == [0x84, 0x03, 0x10, 0x00, 0x64, 0xCC])
    }

    @Test("Get VCP packet matches the DDC/CI framing")
    func readPacket() {
        let packet = DDCProtocol.readRequest(vcp: .brightness)
        #expect(packet == [0x82, 0x01, 0x10, 0xAC])
    }

    @Test("Checksum XORs the seed with every byte")
    func checksum() {
        #expect(DDCProtocol.checksum([0x01, 0x02], seed: 0x10) == 0x13)
    }

    @Test("Valid reply parses current and maximum values")
    func parseReply() {
        let header: [UInt8] = [0x6E, 0x88, 0x02, 0x00, 0x10, 0x00, 0x00, 0x64, 0x00, 0x32]
        let reply = header + [DDCProtocol.checksum(header, seed: 0x50)]
        guard case let .reading(reading) = DDCProtocol.parseReply(reply, expecting: .brightness) else {
            Issue.record("Expected a reading")
            return
        }
        #expect(reading.current == 50)
        #expect(reading.maximum == 100)
        #expect(reading.fraction == 0.5)
    }

    @Test("Length byte echoing the data address is accepted")
    func shiftedLengthByte() {
        let header: [UInt8] = [0x6E, 0x51, 0x02, 0x00, 0x10, 0x00, 0x00, 0x64, 0x00, 0x00]
        let reply = header + [DDCProtocol.checksum(header, seed: 0x50)]
        guard case let .reading(reading) = DDCProtocol.parseReply(reply, expecting: .brightness) else {
            Issue.record("Expected a reading")
            return
        }
        #expect(reading.current == 0)
    }

    @Test("Unsupported result is reported separately")
    func unsupported() {
        let header: [UInt8] = [0x6E, 0x88, 0x02, 0x01, 0x10, 0x00, 0x00, 0x00, 0x00, 0x00]
        let reply = header + [DDCProtocol.checksum(header, seed: 0x50)]
        #expect(DDCProtocol.parseReply(reply, expecting: .brightness) == .unsupported)
    }

    @Test("Bad checksum, wrong VCP echo, or short replies are invalid")
    func invalidReplies() {
        let header: [UInt8] = [0x6E, 0x88, 0x02, 0x00, 0x10, 0x00, 0x00, 0x64, 0x00, 0x32]
        #expect(DDCProtocol.parseReply(header + [0], expecting: .brightness) == .invalid)
        #expect(DDCProtocol.parseReply(header + [0xAA], expecting: .contrast) == .invalid)
        #expect(DDCProtocol.parseReply([0x6E, 0x88], expecting: .brightness) == .invalid)
    }

    @Test("Level and DDC value conversions round")
    func scaling() {
        #expect(DDCScale.value(level: 0.5, maximum: 100) == 50)
        #expect(DDCScale.value(level: 1, maximum: 100) == 100)
        #expect(DDCScale.value(level: 2, maximum: 100) == 100)
        #expect(DDCScale.value(level: 0.5, maximum: 0) == 0)
        #expect(DDCScale.level(value: 50, maximum: 100) == 0.5)
        #expect(DDCScale.level(value: 50, maximum: 0) == 0)
    }
}
