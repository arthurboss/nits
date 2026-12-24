import NitsCore
import Testing
@testable import NitsPlatform

@MainActor
@Suite("Display presence classification")
struct DisplayPresenceClassificationTests {
    @Test("A built-in is always recognized first")
    func builtInWins() {
        #expect(DisplayPresenceCollector.classify(
            isBuiltIn: true, vendor: 0, model: 0, name: "BetterDisplay"
        ) == .builtIn)
    }

    @Test("DisplayLink adapters are recognized by vendor")
    func displayLinkVendor() {
        #expect(DisplayPresenceCollector.classify(
            isBuiltIn: false, vendor: 0x17E9, model: 1, name: "Monitor"
        ) == .displayLink)
    }

    @Test("Sidecar and AirPlay names are recognized")
    func remoteNames() {
        #expect(DisplayPresenceCollector.classify(
            isBuiltIn: false, vendor: 1, model: 1, name: "Sidecar Display"
        ) == .sidecar)
        #expect(DisplayPresenceCollector.classify(
            isBuiltIn: false, vendor: 1, model: 1, name: "AirPlay"
        ) == .airPlay)
    }

    @Test("A zero identity is treated as virtual, never physical")
    func zeroIdentityIsVirtual() {
        // A SkyLight phantom reports vendor 0, model 0 and a 1x1 mode.
        #expect(DisplayPresenceCollector.classify(
            isBuiltIn: false, vendor: 0, model: 0, name: ""
        ) == .virtual)
    }

    @Test("A zero-identity panel on a real external transport is physical")
    func zeroIdentityOnExternalTransport() {
        // Real monitors behind a KVM, dock or capture adapter can report no EDID
        // identity (vendor 0, model 0) while still driving the external display
        // engine at a normal desktop mode.
        #expect(DisplayPresenceCollector.classify(
            isBuiltIn: false,
            vendor: 0,
            model: 0,
            name: "",
            hasPhysicalTransport: true,
            hasPlausibleMode: true
        ) == .unknown)
    }

    @Test("Zero identity without an external transport stays virtual")
    func zeroIdentityWithoutTransportStaysVirtual() {
        let phantomMode = DisplayPresenceCollector.classify(
            isBuiltIn: false,
            vendor: 0,
            model: 0,
            name: "",
            hasPhysicalTransport: false,
            hasPlausibleMode: true
        )
        let phantomDisplay = DisplayPresenceCollector.classify(
            isBuiltIn: false,
            vendor: 0,
            model: 0,
            name: "",
            hasPhysicalTransport: false,
            hasPlausibleMode: false
        )
        #expect(phantomMode == .virtual)
        #expect(phantomDisplay == .virtual)
    }

    @Test("A zero-identity transport with a degenerate mode stays virtual")
    func zeroIdentityDegenerateModeStaysVirtual() {
        #expect(DisplayPresenceCollector.classify(
            isBuiltIn: false,
            vendor: 0,
            model: 0,
            name: "",
            hasPhysicalTransport: true,
            hasPlausibleMode: false
        ) == .virtual)
    }

    @Test("Virtual display names are not physical externals")
    func virtualNames() {
        for name in ["BetterDisplay", "Virtual Display", "Dummy 2", "iPad", "DeskPad"] {
            #expect(DisplayPresenceCollector.classify(
                isBuiltIn: false, vendor: 0x1234, model: 0x5678, name: name
            ) == .virtual, "\(name)")
        }
    }

    @Test("A named panel with a real identity is still physical")
    func physicalPanel() {
        #expect(DisplayPresenceCollector.classify(
            isBuiltIn: false, vendor: 0x10AC, model: 0xD066, name: "DELL U2720Q"
        ) == .unknown)
    }

    @Test("An explicit virtual hint wins over an otherwise real identity")
    func hintWins() {
        #expect(DisplayPresenceCollector.classify(
            isBuiltIn: false,
            vendor: 0x10AC,
            model: 0xD066,
            name: "Monitor",
            isVirtualHint: true
        ) == .virtual)
    }
}
