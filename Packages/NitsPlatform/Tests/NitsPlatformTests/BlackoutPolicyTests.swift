import CoreGraphics
import Testing
@testable import NitsPlatform

@Suite("Blackout policy")
struct BlackoutPolicyTests {
    @Test("Single display cannot be blacked out")
    func singleDisplayDisallowed() {
        let builtIn = makeState(id: 1, isBuiltin: true, combined: 1)
        #expect(!BlackoutPolicy.allowsBlackout(for: 1, states: [builtIn]))
    }

    @Test("Built-in display can be blacked out when an external display is visible")
    func builtInWithExternalAllowed() {
        let builtIn = makeState(id: 1, isBuiltin: true, combined: 1)
        let external = makeState(id: 2, isBuiltin: false, combined: 0.8)
        #expect(BlackoutPolicy.allowsBlackout(for: 1, states: [builtIn, external]))
    }

    @Test("Display cannot be blacked out when the only other display is already black")
    func lastVisibleDisplayDisallowed() {
        let builtIn = makeState(id: 1, isBuiltin: true, combined: 0)
        let external = makeState(id: 2, isBuiltin: false, combined: 1)
        #expect(!BlackoutPolicy.allowsBlackout(for: 2, states: [builtIn, external]))
    }

    @Test("Unsupported brightness route cannot black out")
    func unsupportedRouteDisallowed() {
        let target = makeState(id: 1, isBuiltin: true, combined: 1, route: .unsupported)
        let external = makeState(id: 2, isBuiltin: false, combined: 1)
        #expect(!BlackoutPolicy.allowsBlackout(for: 1, states: [target, external]))
    }

    @Test("Unknown display cannot black out")
    func unknownDisplayDisallowed() {
        let external = makeState(id: 2, isBuiltin: false, combined: 1)
        #expect(!BlackoutPolicy.allowsBlackout(for: 1, states: [external]))
    }

    private func makeState(
        id: CGDirectDisplayID,
        isBuiltin: Bool,
        combined: Double,
        route: BrightnessRoute = .displayServices
    ) -> DisplayBrightnessState {
        DisplayBrightnessState(
            displayID: id,
            identityKey: "test-\(id)",
            name: "Display \(id)",
            isBuiltin: isBuiltin,
            combined: combined,
            hardware: nil,
            softwareFactor: combined,
            route: route,
            ddcAvailable: false,
            supportsPanelOff: false,
            isPanelOff: false,
            isAutoBrightnessEnabled: false,
            statusMessage: nil,
            warning: nil
        )
    }
}
