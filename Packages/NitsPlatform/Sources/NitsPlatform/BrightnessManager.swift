import AppKit
import CoreGraphics
import Foundation
import NitsCore
import Observation

public enum BrightnessRoute: String, Equatable, Sendable {
    case displayServices
    case ddc
    case gamma
    case overlay
    case unsupported

    public var label: String {
        switch self {
        case .displayServices: "Built-in brightness (DisplayServices)"
        case .ddc: "Hardware brightness (DDC/CI)"
        case .gamma: "Software dimming (gamma)"
        case .overlay: "Dimming overlay"
        case .unsupported: "Brightness unavailable"
        }
    }
}

public struct DisplayBrightnessState: Identifiable, Equatable, Sendable {
    public let displayID: CGDirectDisplayID
    public let identityKey: String
    public var name: String
    public let isBuiltin: Bool
    /// Single slider position, 0...1. 0 means black.
    public var combined: Double
    /// Hardware level when the route exposes one; nil for pure software routes.
    public var hardware: Double?
    /// Factor multiplied into the baseline gamma table.
    public var softwareFactor: Double
    public var route: BrightnessRoute
    public var ddcAvailable: Bool
    public var supportsPanelOff: Bool
    public var isPanelOff: Bool
    public var isAutoBrightnessEnabled: Bool
    /// Actionable problem, e.g. a failed DDC write.
    public var statusMessage: String?
    /// Non-blocking advisory, e.g. Auto Brightness is on.
    public var warning: String?

    public var id: CGDirectDisplayID { displayID }
    public var percentage: Int { Int((combined * 100).rounded()) }
    public var isBlackout: Bool { softwareFactor <= 0 || combined <= 0 }
    public var canAdjust: Bool { route != .unsupported }
}

/// Routes brightness per display and keeps hardware, gamma, and overlay in sync.
///
/// Slider mapping is owned by `BrightnessCurve`: hardware is quantized to a
/// fixed number of levels and gamma trims between them, so 2% steps stay smooth
/// and the hardware never turns the backlight off while the slider is above
/// zero. The bottom of the slider is a zero gamma table with the backlight on.
/// Displays that ignore gamma (AirPlay, DisplayLink, virtual) use the black
/// overlay instead. DDC writes run off-main on the DDC service's serial queue.
@MainActor
@Observable
public final class BrightnessManager {
    public private(set) var states: [DisplayBrightnessState] = []

    @ObservationIgnored
    public var onBrightnessChange: ((DisplayBrightnessState) -> Void)?

    private let displayServicesCurve: BrightnessCurve
    private let ddcCurve: BrightnessCurve
    private let store: BrightnessStore
    private let ddc = DDCService()
    private let gamma = GammaService()
    private let overlays = OverlayService()

    @ObservationIgnored
    private var monitor: DisplayConfigurationMonitor?
    @ObservationIgnored
    private var wakeObserver: NSObjectProtocol?
    @ObservationIgnored
    private var pendingDDCWrites: [CGDirectDisplayID: Task<Void, Never>] = [:]
    @ObservationIgnored
    private var observingSystemBrightness: Set<CGDirectDisplayID> = []
    @ObservationIgnored
    private var isRunning = false

    public init(
        displayServicesCurve: BrightnessCurve = BrightnessCurve(hardwareSteps: 16),
        ddcCurve: BrightnessCurve = BrightnessCurve(hardwareSteps: 100),
        store: BrightnessStore = BrightnessStore()
    ) {
        self.displayServicesCurve = displayServicesCurve
        self.ddcCurve = ddcCurve
        self.store = store
    }

    private func curve(for route: BrightnessRoute) -> BrightnessCurve {
        switch route {
        case .ddc: ddcCurve
        case .displayServices, .gamma, .overlay, .unsupported: displayServicesCurve
        }
    }

    // MARK: - Lifecycle

    public func start() async {
        guard !isRunning else {
            await refresh()
            return
        }
        isRunning = true
        installObservers()
        await refresh(reapply: true)
    }

    public func stop() {
        isRunning = false
        monitor = nil
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
            self.wakeObserver = nil
        }
        for displayID in observingSystemBrightness {
            DisplayServicesAPI.stopObservingBrightnessChanges(for: displayID)
        }
        observingSystemBrightness.removeAll()
        for task in pendingDDCWrites.values {
            task.cancel()
        }
        pendingDDCWrites.removeAll()
        overlays.hideAll()
        gamma.resetAll()
    }

    /// Return every display to its own gamma ramp and drop overlays. Called on
    /// quit so no dimming or blackout survives the app.
    public func restoreAll() {
        overlays.hideAll()
        gamma.resetAll()
        states.removeAll()
    }

    public func state(for displayID: CGDirectDisplayID) -> DisplayBrightnessState? {
        states.first { $0.displayID == displayID }
    }

    /// Display the keyboard brightness keys should move: the built-in panel
    /// when it is present, otherwise the main display. nil when neither can be
    /// adjusted, which lets the system keep handling the keys.
    public var keyTargetDisplayID: CGDirectDisplayID? {
        if let builtIn = states.first(where: { $0.isBuiltin && $0.canAdjust }) {
            return builtIn.displayID
        }
        let main = CGMainDisplayID()
        guard let state = state(for: main), state.canAdjust else { return nil }
        return main
    }

    /// Moves the keyboard target by exactly one 2% step. The existing curve
    /// applies hardware and gamma, and `onBrightnessChange` shows the HUD.
    public func stepForBrightnessKey(_ direction: BrightnessKeyDirection) {
        guard let displayID = keyTargetDisplayID,
              let state = state(for: displayID)
        else { return }
        let next = BrightnessKeyStepper.next(from: state.combined, direction: direction)
        setCombined(next, for: displayID)
    }

    // MARK: - DDC quiescing

    /// Parks DDC/I2C traffic while another component runs a display transaction.
    /// Suspensions nest; every `suspendDDC` needs one `resumeDDC`.
    public var isDDCSuspended: Bool { ddc.isSuspended }

    public func suspendDDC() async {
        await ddc.suspend()
    }

    /// Blocking variant for termination paths that cannot await.
    public func suspendDDCBlocking() {
        ddc.suspendBlocking()
    }

    public func resumeDDC() {
        ddc.resume()
    }

    // MARK: - Refresh / topology

    public func refresh(reapply: Bool = true) async {
        // A refresh rebuilds EDID channels over I2C; skip it entirely while a
        // display transaction holds the hardware.
        guard !ddc.isSuspended else { return }
        let displays = DisplayAPI.snapshot()
        let externalIDs = displays
            .filter { !$0.identity.isBuiltin }
            .map(\.displayID)
        let ddcIDs = await ddc.refresh(displayIDs: externalIDs)

        let previous = Dictionary(uniqueKeysWithValues: states.map { ($0.displayID, $0) })
        var next: [DisplayBrightnessState] = []
        var activeIDs = Set<CGDirectDisplayID>()

        for display in displays {
            guard display.isActive else { continue }
            let displayID = display.displayID
            activeIDs.insert(displayID)
            let route = resolveRoute(for: display, hasDDC: ddcIDs.contains(displayID))

            var state: DisplayBrightnessState
            if let prior = previous[displayID], prior.identityKey == display.identity.persistenceKey {
                state = prior
                state.name = display.name
                state.route = route
                state.ddcAvailable = ddcIDs.contains(displayID)
                state.supportsPanelOff = route == .ddc
                state.isAutoBrightnessEnabled = DisplayServicesAPI.isAutoBrightnessEnabled(displayID) ?? false
                if !state.supportsPanelOff { state.isPanelOff = false }
                normalize(&state)
                refreshWarnings(&state)
                if reapply {
                    state = apply(state)
                }
            } else {
                gamma.invalidate(for: displayID)
                overlays.hide(for: displayID)
                state = await makeState(
                    for: display,
                    route: route,
                    ddcAvailable: ddcIDs.contains(displayID),
                    reapply: reapply
                )
            }
            next.append(state)
        }

        for (displayID, _) in previous where !activeIDs.contains(displayID) {
            gamma.invalidate(for: displayID)
            overlays.hide(for: displayID)
            pendingDDCWrites[displayID]?.cancel()
            pendingDDCWrites.removeValue(forKey: displayID)
        }

        states = next.sorted { lhs, rhs in
            if lhs.isBuiltin != rhs.isBuiltin { return lhs.isBuiltin }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
        updateSystemBrightnessObservation()
    }

    /// Keeps the HUD and the stored state in sync with macOS-originated changes
    /// (keyboard brightness keys, Control Center, System Settings).
    private func updateSystemBrightnessObservation() {
        let displayIDs = Set(
            states
                .filter { $0.route == .displayServices }
                .map(\.displayID)
        )
        for displayID in observingSystemBrightness.subtracting(displayIDs) {
            DisplayServicesAPI.stopObservingBrightnessChanges(for: displayID)
            observingSystemBrightness.remove(displayID)
        }
        for displayID in displayIDs.subtracting(observingSystemBrightness) {
            DisplayServicesAPI.observeBrightnessChanges(for: displayID) { [weak self] changedID in
                Task { @MainActor [weak self] in
                    self?.systemBrightnessChanged(changedID)
                }
            }
            observingSystemBrightness.insert(displayID)
        }
    }

    private func systemBrightnessChanged(_ displayID: CGDirectDisplayID) {
        guard let index = states.firstIndex(where: { $0.displayID == displayID }),
              states[index].route == .displayServices,
              let reading = DisplayServicesAPI.brightness(for: displayID)
        else { return }

        // Our own writes come back as notifications. Only react when the
        // hardware value actually moved; a gamma trim does not change it.
        let hardware = Double(reading)
        guard abs(hardware - (states[index].hardware ?? -1)) > 0.005 else { return }

        // macOS moved the hardware level on its own (brightness keys, Control
        // Center, System Settings). Adopt that level as the slider position.
        var state = states[index]

        // macOS switched the backlight off. Track zero exactly instead of the
        // lit floor, so the next key-up is adopted as a change; rewriting the
        // hardware to the floor here would make that press look unchanged.
        if hardware <= 0 {
            state.combined = 0
            state.hardware = 0
            state.softwareFactor = 0
            refreshWarnings(&state)
            states[index] = state
            store.save(BrightnessSetting(combined: 0), for: state.identityKey)
            onBrightnessChange?(state)
            return
        }

        // The old gamma trim no longer belongs to the new position. Adopting
        // snaps the reading to the hardware grid, and `apply` rewrites both
        // hardware and gamma so the state, the panel, and the next readback
        // agree. Our own writes read back equal, so they do not loop.
        state.combined = displayServicesCurve.combined(hardware: hardware, softwareFactor: 1)
        normalize(&state)
        refreshWarnings(&state)
        states[index] = state
        state = apply(state)
        store.save(BrightnessSetting(combined: state.combined), for: state.identityKey)
        onBrightnessChange?(state)
    }

    private func makeState(
        for display: ConnectedDisplay,
        route: BrightnessRoute,
        ddcAvailable: Bool,
        reapply: Bool
    ) async -> DisplayBrightnessState {
        let displayID = display.displayID
        let persisted = store.setting(for: display.identity.persistenceKey)
        var combined = persisted?.combined ?? 1

        if persisted == nil {
            combined = await adoptedCombined(for: display, route: route)
        }

        if route != .overlay, route != .unsupported {
            gamma.prepare(for: displayID, tableSize: curve(for: route).gammaTableSize)
        }

        var state = DisplayBrightnessState(
            displayID: displayID,
            identityKey: display.identity.persistenceKey,
            name: display.name,
            isBuiltin: display.identity.isBuiltin,
            combined: combined,
            hardware: nil,
            softwareFactor: 1,
            route: route,
            ddcAvailable: ddcAvailable,
            supportsPanelOff: route == .ddc,
            isPanelOff: false,
            isAutoBrightnessEnabled: DisplayServicesAPI.isAutoBrightnessEnabled(displayID) ?? false,
            statusMessage: nil,
            warning: nil
        )
        normalize(&state)
        refreshWarnings(&state)

        if reapply, persisted != nil {
            state = apply(state)
        } else if route == .overlay, state.combined < 1 {
            overlays.show(factor: state.combined, for: displayID)
        }
        return state
    }

    private func adoptedCombined(for display: ConnectedDisplay, route: BrightnessRoute) async -> Double {
        switch route {
        case .displayServices:
            guard let value = DisplayServicesAPI.brightness(for: display.displayID) else { return 1 }
            return curve(for: route).combined(hardware: Double(value), softwareFactor: 1)
        case .ddc:
            guard let reading = await ddc.currentBrightness(for: display.displayID),
                  let level = reading.fraction
            else { return 1 }
            return curve(for: route).combined(hardware: level, softwareFactor: 1)
        case .gamma, .overlay, .unsupported:
            return 1
        }
    }

    private func resolveRoute(for display: ConnectedDisplay, hasDDC: Bool) -> BrightnessRoute {
        let displayID = display.displayID
        let nativeBrightness = display.identity.isBuiltin
            || (DisplayTopology.isAppleDisplay(displayID) && DisplayServicesAPI.canChangeBrightness(displayID))
        if nativeBrightness {
            return .displayServices
        }
        if hasDDC {
            return .ddc
        }
        if DisplayTopology.supportsGammaDimming(displayID) {
            return .gamma
        }
        return display.isActive ? .overlay : .unsupported
    }

    // MARK: - User actions

    public func setCombined(_ value: Double, for displayID: CGDirectDisplayID) {
        guard let index = states.firstIndex(where: { $0.displayID == displayID }) else { return }
        var state = states[index]
        // User-driven changes snap to the 2% grid. Adopted hardware levels and
        // values loaded from the store stay exact, so an upgrade does not shift
        // an existing brightness that the panel reported at a different step.
        state.combined = BrightnessCurve.snapToGrid(value)
        state.statusMessage = nil
        normalize(&state)

        // Publish the new position before touching hardware or gamma tables.
        // Some external panels take tens of milliseconds to answer a brightness
        // or transfer-table write; the HUD must not wait for them.
        states[index] = state
        onBrightnessChange?(state)

        let applied = apply(state)
        store.save(BrightnessSetting(combined: applied.combined), for: applied.identityKey)

        // A write can fail and change the route (DisplayServices -> gamma).
        // Surface that in the HUD without repeating the common case.
        if applied.route != state.route || applied.statusMessage != state.statusMessage {
            onBrightnessChange?(applied)
        }
    }

    /// Whether a blackout would leave another active display visible.
    public func canBlackout(for displayID: CGDirectDisplayID) -> Bool {
        BlackoutPolicy.allowsBlackout(for: displayID, states: states)
    }

    /// Software black: an all-zero gamma table or a fully opaque overlay. The
    /// panel backlight stays on. This is not the same as DDC panel power off.
    public func blackout(for displayID: CGDirectDisplayID) {
        guard canBlackout(for: displayID) else { return }
        setCombined(0, for: displayID)
    }

    /// DDC VCP 0xD6: switches the monitor's own power state. Only offered on
    /// DDC routes; the UI must keep the wording honest.
    public func setPanelOff(_ off: Bool, for displayID: CGDirectDisplayID) async {
        guard let index = states.firstIndex(where: { $0.displayID == displayID }) else { return }
        let state = states[index]
        guard state.route == .ddc, !ddc.isSuspended else { return }

        let succeeded = await ddc.setPanelPower(!off, for: displayID)
        guard let currentIndex = states.firstIndex(where: { $0.displayID == displayID }) else { return }
        var current = states[currentIndex]
        if succeeded {
            current.isPanelOff = off
            current.statusMessage = nil
            if !off {
                normalize(&current)
                current = apply(current)
            }
        } else {
            current.statusMessage = "Panel power is not supported by this DDC channel."
        }
        states[currentIndex] = current
    }

    // MARK: - Applying state

    @discardableResult
    private func apply(_ state: DisplayBrightnessState) -> DisplayBrightnessState {
        var current = state
        switch state.route {
        case .displayServices:
            let position = curve(for: state.route).position(forCombined: state.combined)
            current.hardware = position.hardware
            current.softwareFactor = position.softwareFactor
            let wroteHardware = DisplayServicesAPI.setBrightness(
                Float(position.hardware),
                for: state.displayID
            )
            let wroteGamma = gamma.apply(factor: position.softwareFactor, for: state.displayID)
            if !wroteHardware {
                current.route = .gamma
                current.hardware = nil
                current.softwareFactor = current.combined
                current.ddcAvailable = false
                current.supportsPanelOff = false
                current.statusMessage = "DisplayServices write failed; using software dimming."
                _ = gamma.apply(factor: current.combined, for: state.displayID)
            } else if !wroteGamma {
                current.statusMessage = "Gamma write failed."
            }
        case .ddc:
            let position = curve(for: state.route).position(forCombined: state.combined)
            current.hardware = position.hardware
            current.softwareFactor = position.softwareFactor
            if !gamma.apply(factor: position.softwareFactor, for: state.displayID) {
                current.statusMessage = "Gamma write failed."
            }
            scheduleDDCWrite(level: position.hardware, for: state.displayID)
        case .gamma:
            current.hardware = nil
            current.softwareFactor = state.combined
            if !gamma.apply(factor: state.combined, for: state.displayID) {
                current.statusMessage = "Gamma write failed."
            }
        case .overlay:
            current.hardware = nil
            current.softwareFactor = state.combined
            overlays.show(factor: state.combined, for: state.displayID)
        case .unsupported:
            break
        }
        if let index = states.firstIndex(where: { $0.displayID == current.displayID }) {
            states[index] = current
        }
        return current
    }

    private func normalize(_ state: inout DisplayBrightnessState) {
        switch state.route {
        case .displayServices, .ddc:
            let curve = self.curve(for: state.route)
            // A value adopted from the panel or loaded from an older build can
            // carry float noise around a hardware level; store the clean level.
            state.combined = curve.snapToHardwareGrid(state.combined)
            let position = curve.position(forCombined: state.combined)
            state.hardware = position.hardware
            state.softwareFactor = position.softwareFactor
        case .gamma, .overlay:
            state.hardware = nil
            state.softwareFactor = state.combined
        case .unsupported:
            state.hardware = nil
            state.softwareFactor = 1
        }
    }

    private func scheduleDDCWrite(level: Double, for displayID: CGDirectDisplayID) {
        pendingDDCWrites[displayID]?.cancel()
        let task = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(40))
            guard !Task.isCancelled, let self else { return }
            // A parked queue reports failure; it is not a monitor fault.
            guard !self.ddc.isSuspended else { return }
            let succeeded = await self.ddc.setBrightness(level: level, for: displayID)
            guard !Task.isCancelled else { return }
            if !succeeded {
                self.fallBackToGamma(
                    for: displayID,
                    reason: "DDC write failed (macOS HDMI/DDC issue); using software dimming."
                )
            }
        }
        pendingDDCWrites[displayID] = task
    }

    private func fallBackToGamma(for displayID: CGDirectDisplayID, reason: String) {
        guard let index = states.firstIndex(where: { $0.displayID == displayID }) else { return }
        var state = states[index]
        guard state.route != .overlay else { return }
        state.route = .gamma
        state.hardware = nil
        state.softwareFactor = state.combined
        state.ddcAvailable = false
        state.supportsPanelOff = false
        state.isPanelOff = false
        state.statusMessage = reason
        states[index] = state
        _ = gamma.apply(factor: state.combined, for: displayID)
    }

    private func refreshWarnings(_ state: inout DisplayBrightnessState) {
        if state.isAutoBrightnessEnabled {
            state.warning = "Auto Brightness is on; macOS may override manual changes."
        } else {
            state.warning = nil
        }
    }

    // MARK: - Observers

    private func installObservers() {
        monitor = DisplayConfigurationMonitor(debounce: 0.5) { [weak self] in
            Task { await self?.refresh(reapply: true) }
        }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.overlays.repositionAll()
                self.gamma.reapplyAll()
                await self.refresh(reapply: true)
            }
        }
    }
}
