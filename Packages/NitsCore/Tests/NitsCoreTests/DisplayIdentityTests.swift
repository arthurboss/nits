import Testing
@testable import NitsCore

@Suite("Display identity")
struct DisplayIdentityTests {
    private func identity(
        serialString: String? = nil,
        systemUUID: String? = "37D8832A-2D66-02CA-B9F7-8F30A301B230",
        unitNumber: UInt32 = 1,
        location: String? = nil
    ) -> DisplayIdentity {
        DisplayIdentity(
            vendor: 0x10AC,
            model: 0xD066,
            serial: 0,
            serialString: serialString,
            systemUUID: systemUUID,
            unitNumber: unitNumber,
            location: location,
            name: "Test Display",
            isBuiltin: false
        )
    }

    @Test("Serial string is preferred over system UUID")
    func serialStringWins() {
        let value = identity(serialString: " abc123 ")
        #expect(value.persistenceKey == "serial:10ac:d066:ABC123")
    }

    @Test("Placeholder serial strings fall back to system UUID")
    func placeholderSerialFallsBack() {
        #expect(identity(serialString: "0").persistenceKey.hasPrefix("uuid:"))
        #expect(identity(serialString: "   ").persistenceKey.hasPrefix("uuid:"))
    }

    @Test("Without serial or UUID the connection identifies the display")
    func connectionFallback() {
        #expect(identity(systemUUID: nil, unitNumber: 2, location: "port-2").persistenceKey == "conn:10ac:d066:0:port-2")
        #expect(identity(systemUUID: nil, unitNumber: 2).persistenceKey == "conn:10ac:d066:0:unit2")
    }

    @Test("Duplicate keys identify ambiguous identical displays")
    func duplicateKeys() {
        let first = identity(serialString: nil, systemUUID: "SAME")
        let second = identity(serialString: nil, systemUUID: "SAME")
        let unique = identity(serialString: "UNIQUE")
        let duplicates = IdentityResolver.ambiguousKeys(for: [first, second, unique])
        #expect(duplicates == ["uuid:SAME"])
        #expect(IdentityResolver.isAmbiguous(first, among: [first, second, unique]))
        #expect(!IdentityResolver.isAmbiguous(unique, among: [first, second, unique]))
    }

    @Test("HiDPI modes report logical and backing size")
    func hiDPIMode() {
        let mode = ModeDescriptor(
            ioDisplayModeID: 42,
            width: 1920,
            height: 1080,
            pixelWidth: 3840,
            pixelHeight: 2160,
            refreshRate: 120
        )
        #expect(mode.isHiDPI)
        #expect(mode.resolutionLabel == "1920 × 1080 HiDPI")
        #expect(mode.refreshLabel == "120 Hz")
    }

    @Test("Modes without a refresh rate hide the refresh label")
    func unknownRefresh() {
        let builtin = ModeDescriptor(
            ioDisplayModeID: 1,
            width: 1512,
            height: 982,
            pixelWidth: 3024,
            pixelHeight: 1964,
            refreshRate: 0
        )
        #expect(builtin.refreshLabel == nil)

        let external = ModeDescriptor(
            ioDisplayModeID: 2,
            width: 1920,
            height: 1080,
            pixelWidth: 1920,
            pixelHeight: 1080,
            refreshRate: 59.94
        )
        #expect(!external.isHiDPI)
        #expect(external.refreshLabel == "59.94 Hz")
    }
}
