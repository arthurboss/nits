import Foundation
import Testing
@testable import NitsCore

@Suite("Built-in display rules")
struct BuiltInDisplayRulesTests {
    private func builtIn(
        id: UInt32 = 1,
        online: Bool = true,
        active: Bool = true,
        asleep: Bool = false
    ) -> DisplayPresence {
        DisplayPresence(
            displayID: id,
            persistenceKey: "builtin:1",
            kind: .builtIn,
            isOnline: online,
            isActive: active,
            isAsleep: asleep,
            name: "Built-in"
        )
    }

    private func external(
        id: UInt32,
        key: String,
        kind: DisplayConnectionKind = .usbC,
        online: Bool = true,
        active: Bool = true,
        asleep: Bool = false
    ) -> DisplayPresence {
        DisplayPresence(
            displayID: id,
            persistenceKey: key,
            kind: kind,
            isOnline: online,
            isActive: active,
            isAsleep: asleep
        )
    }

    @Test("A built-in alone may never be turned off")
    func refusesLastDisplay() {
        let displays = [builtIn()]
        #expect(BuiltInDisplayRules.manualAction(displays: displays, supportsDisabling: true)
            == .blocked(.fewerThanTwoPhysicalDisplays))
    }

    @Test("A built-in plus one physical external may be turned off")
    func allowsBuiltInWithExternal() {
        let displays = [builtIn(), external(id: 2, key: "ext")]
        #expect(BuiltInDisplayRules.manualAction(displays: displays, supportsDisabling: true)
            == .disable(displayID: 1))
    }

    @Test("A physical external with no EDID identity still allows the built-in off")
    func allowsBuiltInWithZeroIdentityExternal() {
        // This monitor reports vendor 0, model 0 (KVM/dock/capture adapter without
        // EDID) but is a real panel on the external display engine, so the
        // classifier marks it `unknown`, not `virtual`.
        let panel = DisplayPresence(
            displayID: 2,
            persistenceKey: "external",
            kind: .unknown,
            isOnline: true,
            isActive: true,
            isMain: true,
            vendor: 0,
            model: 0,
            name: ""
        )
        #expect(panel.isPhysicalExternalActive)
        #expect(BuiltInDisplayRules.canDisable(
            displays: [builtIn(), panel],
            supportsDisabling: true
        ))
        #expect(BuiltInDisplayRules.manualAction(
            displays: [builtIn(), panel],
            supportsDisabling: true
        ) == .disable(displayID: 1))
    }

    @Test("Virtual externals do not count")
    func ignoresVirtualTransports() {
        let virtuals: [DisplayConnectionKind] = [.airPlay, .sidecar, .displayLink, .virtual]
        for kind in virtuals {
            let displays = [builtIn(), external(id: 2, key: "virtual", kind: kind)]
            #expect(BuiltInDisplayRules.manualAction(displays: displays, supportsDisabling: true)
                == .blocked(.fewerThanTwoPhysicalDisplays), "\(kind)")
        }
    }

    @Test("An offline SkyLight phantom never counts as a physical external")
    func offlinePhantomIsIgnored() {
        let phantom = DisplayPresence(
            displayID: 3,
            persistenceKey: "phantom",
            kind: .unknown,
            isOnline: false,
            isActive: false,
            vendor: 0,
            model: 0,
            name: ""
        )
        #expect(!phantom.isPhysicalExternalActive)
        #expect(BuiltInDisplayRules.manualAction(
            displays: [builtIn(), phantom],
            supportsDisabling: true
        ) == .blocked(.fewerThanTwoPhysicalDisplays))
    }

    @Test("A virtual external next to a physical one is ignored but harmless")
    func mixedExternalKinds() {
        let displays = [
            builtIn(),
            external(id: 2, key: "real"),
            external(id: 3, key: "airplay", kind: .airPlay),
        ]
        #expect(BuiltInDisplayRules.manualAction(displays: displays, supportsDisabling: true)
            == .disable(displayID: 1))
    }

    @Test("Displays that are asleep block a toggle")
    func refusesAsleepDisplays() {
        let displays = [builtIn(asleep: true), external(id: 2, key: "ext")]
        #expect(BuiltInDisplayRules.manualAction(displays: displays, supportsDisabling: true)
            == .blocked(.displaysAsleep))
    }

    @Test("The UI gate offers off only when the disable rules allow it")
    func uiGateMatchesDisableRules() {
        #expect(BuiltInDisplayRules.canDisable(
            displays: [builtIn(), external(id: 2, key: "ext")],
            supportsDisabling: true
        ))
        #expect(!BuiltInDisplayRules.canDisable(displays: [builtIn()], supportsDisabling: true))
        #expect(!BuiltInDisplayRules.canDisable(
            displays: [builtIn(), external(id: 2, key: "airplay", kind: .airPlay)],
            supportsDisabling: true
        ))
        #expect(!BuiltInDisplayRules.canDisable(
            displays: [builtIn(), external(id: 2, key: "ext")],
            supportsDisabling: true,
            displaysAsleep: true
        ))
        #expect(!BuiltInDisplayRules.canDisable(
            displays: [builtIn(), external(id: 2, key: "ext")],
            supportsDisabling: false
        ))
    }

    @Test("A disabled built-in is brought back by the manual toggle")
    func manualEnable() {
        let displays = [builtIn(online: false, active: false), external(id: 2, key: "ext")]
        #expect(BuiltInDisplayRules.manualAction(displays: displays, supportsDisabling: true)
            == .enable(displayID: 1))
    }

    @Test("Intel and missing symbols block instead of guessing")
    func unsupportedPlatform() {
        let displays = [builtIn(), external(id: 2, key: "ext")]
        #expect(BuiltInDisplayRules.manualAction(displays: displays, supportsDisabling: false)
            == .blocked(.unsupportedPlatform))
    }

    @Test("The auto rule turns the built-in off when an external is active")
    func autoRuleDisables() {
        let displays = [builtIn(), external(id: 2, key: "ext")]
        #expect(BuiltInDisplayRules.autoAction(
            displays: displays,
            autoTurnOffEnabled: true,
            parked: nil,
            supportsDisabling: true
        ) == .disable(displayID: 1))
    }

    @Test("The auto rule leaves the built-in alone without an external")
    func autoRuleLeavesLoneDisplay() {
        let displays = [builtIn()]
        #expect(BuiltInDisplayRules.autoAction(
            displays: displays,
            autoTurnOffEnabled: true,
            parked: nil,
            supportsDisabling: true
        ) == .none)
    }

    @Test("The auto rule restores the built-in when the external leaves")
    func autoRuleRestores() {
        let displays = [builtIn(online: false, active: false)]
        #expect(BuiltInDisplayRules.autoAction(
            displays: displays,
            autoTurnOffEnabled: true,
            parked: ParkedBuiltInRecord(builtInKey: "builtin:1", companionKeys: ["ext"]),
            supportsDisabling: true
        ) == .enable(displayID: 1))
    }

    @Test("With the auto rule off only parked companions trigger")
    func parkedCompanionOnly() {
        let unrelated = [builtIn(), external(id: 2, key: "other-monitor")]
        #expect(BuiltInDisplayRules.autoAction(
            displays: unrelated,
            autoTurnOffEnabled: false,
            parked: ParkedBuiltInRecord(builtInKey: "builtin:1", companionKeys: ["ext"]),
            supportsDisabling: true
        ) == .none)

        let matching = [builtIn(), external(id: 2, key: "ext")]
        #expect(BuiltInDisplayRules.autoAction(
            displays: matching,
            autoTurnOffEnabled: false,
            parked: ParkedBuiltInRecord(builtInKey: "builtin:1", companionKeys: ["ext"]),
            supportsDisabling: true
        ) == .disable(displayID: 1))
    }

    @Test("A parked external that leaves restores the built-in")
    func parkedRestoresWhenCompanionLeaves() {
        let displays = [builtIn(online: false, active: false)]
        #expect(BuiltInDisplayRules.autoAction(
            displays: displays,
            autoTurnOffEnabled: false,
            parked: ParkedBuiltInRecord(builtInKey: "builtin:1", companionKeys: ["ext"]),
            supportsDisabling: true
        ) == .enable(displayID: 1))
    }

    @Test("Unplugging the parked companion restores the built-in")
    func parkedRestoresAfterCompanionLeaves() {
        let parked = ParkedBuiltInRecord(builtInKey: "builtin:1", companionKeys: ["ext"])
        let docked = [builtIn(online: false, active: false), external(id: 2, key: "ext")]
        #expect(BuiltInDisplayRules.autoAction(
            displays: docked,
            autoTurnOffEnabled: false,
            parked: parked,
            supportsDisabling: true
        ) == .none)

        let unplugged = [builtIn(online: false, active: false)]
        #expect(BuiltInDisplayRules.autoAction(
            displays: unplugged,
            autoTurnOffEnabled: false,
            parked: parked,
            supportsDisabling: true
        ) == .enable(displayID: 1))
    }

    @Test("A parked built-in with no physical external left is the lone-display state")
    func loneParkedBuiltIn() {
        #expect(BuiltInDisplayRules.isLoneParkedBuiltIn([builtIn(online: false, active: false)]))
        #expect(!BuiltInDisplayRules.isLoneParkedBuiltIn([
            builtIn(online: false, active: false),
            external(id: 2, key: "ext"),
        ]))
        #expect(!BuiltInDisplayRules.isLoneParkedBuiltIn([builtIn()]))
        // AirPlay and other virtual transports never hold the built-in off.
        #expect(BuiltInDisplayRules.isLoneParkedBuiltIn([
            builtIn(online: false, active: false),
            external(id: 3, key: "airplay", kind: .airPlay),
        ]))
    }

    @Test("A parked built-in omitted from the presence list is synthesized offline")
    func synthesizesOmittedParkedBuiltIn() {
        let restored = BuiltInDisplayRules.ensuringBuiltInPresence(
            [],
            knownBuiltInID: 1,
            persistenceKey: "builtin:1"
        )
        #expect(restored.count == 1)
        #expect(restored[0].displayID == 1)
        #expect(restored[0].kind == .builtIn)
        #expect(!restored[0].isOnline)
        #expect(BuiltInDisplayRules.isLoneParkedBuiltIn(restored))
    }

    @Test("A remembered id re-marks a stale built-in entry")
    func recognizesStaleBuiltInEntry() {
        let stale = DisplayPresence(
            displayID: 1,
            persistenceKey: "stale",
            kind: .unknown,
            isOnline: false,
            isActive: false,
            vendor: 1552,
            model: 41052
        )
        let restored = BuiltInDisplayRules.ensuringBuiltInPresence(
            [stale],
            knownBuiltInID: 1,
            persistenceKey: "builtin:1"
        )
        #expect(restored[0].kind == .builtIn)
    }

    @Test("Without a remembered id the display list is unchanged")
    func noRememberedBuiltInLeavesListAlone() {
        let list = [external(id: 2, key: "ext")]
        #expect(BuiltInDisplayRules.ensuringBuiltInPresence(
            list,
            knownBuiltInID: nil,
            persistenceKey: "builtin:0"
        ) == list)
    }

    @Test("An omitted parked built-in is restored by the auto rule")
    func autoRuleRestoresOmittedBuiltIn() {
        let restored = BuiltInDisplayRules.ensuringBuiltInPresence(
            [],
            knownBuiltInID: 1,
            persistenceKey: "builtin:1"
        )
        #expect(BuiltInDisplayRules.autoAction(
            displays: restored,
            autoTurnOffEnabled: false,
            parked: ParkedBuiltInRecord(builtInKey: "builtin:1", companionKeys: ["ext"]),
            supportsDisabling: true
        ) == .enable(displayID: 1))
    }

    @Test("A parked built-in stays off while its companion is still attached")
    func parkedStaysOff() {
        let displays = [builtIn(online: false, active: false), external(id: 2, key: "ext")]
        #expect(BuiltInDisplayRules.autoAction(
            displays: displays,
            autoTurnOffEnabled: false,
            parked: ParkedBuiltInRecord(builtInKey: "builtin:1", companionKeys: ["ext"]),
            supportsDisabling: true
        ) == .none)
    }

    @Test("The parked record merges externals across docks")
    func parkedRecordMerges() {
        let firstDock = [builtIn(), external(id: 2, key: "a")]
        let first = BuiltInDisplayRules.parkedRecord(afterDisablingBuiltIn: firstDock, existing: nil)!
        #expect(first.companionKeys == ["a"])

        let secondDock = [builtIn(), external(id: 3, key: "b")]
        let merged = BuiltInDisplayRules.parkedRecord(afterDisablingBuiltIn: secondDock, existing: first)!
        #expect(merged.companionKeys == ["a", "b"])
    }

    @Test("Disabling without an external records nothing")
    func parkedRecordRequiresExternal() {
        #expect(BuiltInDisplayRules.parkedRecord(
            afterDisablingBuiltIn: [builtIn()],
            existing: nil
        ) == nil)
    }

    @Test("Known M3 portables get the warning")
    func riskDetection() {
        #expect(MacHardwareRisk.caution(forModelIdentifier: "Mac15,12") == .m3PortableReconnectRisk)
        #expect(MacHardwareRisk.caution(forModelIdentifier: "Mac15,13") == .m3PortableReconnectRisk)
        #expect(MacHardwareRisk.caution(forModelIdentifier: "Mac15,6") == .m3PortableReconnectRisk)
        #expect(MacHardwareRisk.caution(forModelIdentifier: "Mac15,7") == .m3PortableReconnectRisk)
        #expect(MacHardwareRisk.caution(forModelIdentifier: "Mac14,15") == .standard)
        #expect(MacHardwareRisk.caution(forModelIdentifier: "Mac16,1") == .standard)
        #expect(MacHardwareRisk.caution(forModelIdentifier: " Mac15,12 ") == .m3PortableReconnectRisk)
    }
}
