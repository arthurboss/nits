import Testing
@testable import NitsCore

@Suite("Display configuration readiness")
struct DisplayConfigurationReadinessTests {
    private func builtIn(online: Bool) -> DisplayPresence {
        DisplayPresence(
            displayID: 1,
            persistenceKey: "builtin:1",
            kind: .builtIn,
            isOnline: online,
            isActive: online,
            name: "Built-in"
        )
    }

    @Test("An active display with a mode keeps the normal reaction")
    func usableDisplayReacts() {
        #expect(DisplayConfigurationReadiness.shouldReact(
            activeDisplaysWithModes: 1,
            builtIn: builtIn(online: true)
        ))
        #expect(DisplayConfigurationReadiness.shouldReact(
            activeDisplaysWithModes: 1,
            builtIn: builtIn(online: false)
        ))
    }

    @Test("A parked built-in with no active display is a state to undo, not to wait out")
    func parkedBuiltInAloneReacts() {
        // Built-in off plus a connected external: the external is still the usable
        // display, so this is normal operation.
        #expect(DisplayConfigurationReadiness.shouldReact(
            activeDisplaysWithModes: 1,
            builtIn: builtIn(online: false)
        ))
        // External unplugged: nothing is active, only the parked built-in remains.
        #expect(DisplayConfigurationReadiness.shouldReact(
            activeDisplaysWithModes: 0,
            builtIn: builtIn(online: false)
        ))
    }

    @Test("No display and no parked built-in is not ready")
    func emptyWithoutParkIsNotReady() {
        #expect(!DisplayConfigurationReadiness.shouldReact(
            activeDisplaysWithModes: 0,
            builtIn: nil
        ))
        #expect(!DisplayConfigurationReadiness.shouldReact(
            activeDisplaysWithModes: 0,
            builtIn: builtIn(online: true)
        ))
    }

    @Test("A parked built-in remembered by the controller reacts even when presence omits it")
    func rememberedParkedBuiltInReacts() {
        #expect(DisplayConfigurationReadiness.shouldReact(
            activeDisplaysWithModes: 0,
            builtIn: nil,
            builtInParked: true
        ))
        #expect(DisplayConfigurationReadiness.shouldReact(
            activeDisplaysWithModes: 0,
            builtIn: builtIn(online: true),
            builtInParked: true
        ))
    }
}
