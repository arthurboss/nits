import CoreGraphics
import Foundation
import NitsCore
import NitsPlatform
import Observation

/// Coordinates mode changes and HiDPI override actions for the UI.
@MainActor
@Observable
final class ResolutionModel {
    @ObservationIgnored var onDisplaysChanged: @MainActor () -> Void = {}
    /// Called after a successful user mode change, once the display list has been
    /// refreshed, so display memory can snapshot the newly applied mode.
    @ObservationIgnored var onUserModeApplied: @MainActor (ConnectedDisplay) -> Void = { _ in }
    /// Wired by the composition root so mode transactions can park DDC/I2C.
    @ObservationIgnored var ddcQuiesce: (@MainActor () async -> Void)?
    @ObservationIgnored var ddcResume: (@MainActor () -> Void)?

    private(set) var busyDisplayID: CGDirectDisplayID?
    private(set) var statusMessage: String?
    private(set) var errorMessage: String?
    /// Incremented after every completed action so views can re-read override state.
    private(set) var actionGeneration = 0

    private let hidpi = HiDPIService()

    init() {
        hidpi.ddcQuiesce = { [weak self] in await self?.ddcQuiesce?() }
        hidpi.ddcResume = { [weak self] in self?.ddcResume?() }
    }

    var isBusy: Bool { busyDisplayID != nil }

    func apply(_ mode: ModeDescriptor, to display: ConnectedDisplay) async {
        guard beginAction(for: display) else { return }
        let result = await DisplayModeApplier.apply(
            mode,
            to: display.displayID,
            scope: .permanently
        )
        let message: String
        if let refresh = mode.refreshLabel {
            message = String(localized: "\(display.name) is now using \(mode.resolutionLabel) at \(refresh).")
        } else {
            message = String(localized: "\(display.name) is now using \(mode.resolutionLabel).")
        }
        finish(result: result.map { _ in message })
        if case .success = result {
            onUserModeApplied(display)
        }
    }

    func applyHiddenHiDPI(for display: ConnectedDisplay) async {
        guard let current = display.currentMode else {
            errorMessage = String(localized: "The display does not report a current mode.")
            return
        }
        guard !current.isHiDPI else {
            errorMessage = String(localized: "The display is already using a HiDPI mode.")
            return
        }
        guard let hidden = hidpi.hiddenMode(matching: current, among: display.hiddenHiDPIModes) else {
            errorMessage = String(localized: "No hidden HiDPI mode is available at \(current.resolutionLabel).")
            return
        }
        guard beginAction(for: display) else { return }
        let result = await hidpi.applyHiddenHiDPIMode(hidden, to: display.displayID)
        let message = String(localized: "\(display.name) is now using \(hidden.resolutionLabel).")
        finish(result: result.map { _ in message })
        if case .success = result {
            onUserModeApplied(display)
        }
    }

    func installStandardOverride(
        for display: ConnectedDisplay,
        format: ScaleResolutionFormat = .standard12
    ) async {
        guard let native = nativeLogicalSize(for: display) else {
            errorMessage = String(localized: "Could not determine the display's native resolution.")
            return
        }
        let plan = HiDPIOverridePlan.standard(
            vendor: display.identity.vendor,
            product: display.identity.model,
            productName: display.name,
            nativeWidth: native.width,
            nativeHeight: native.height,
            format: format
        )
        await install(plan, for: display)
    }

    func installOverride(
        for display: ConnectedDisplay,
        logicalSizes: [LogicalResolution],
        format: ScaleResolutionFormat,
        productName: String?
    ) async {
        guard !logicalSizes.isEmpty else {
            errorMessage = String(localized: "Add at least one custom resolution.")
            return
        }
        let plan = HiDPIOverridePlan(
            vendor: display.identity.vendor,
            product: display.identity.model,
            productName: productName,
            logicalSizes: logicalSizes,
            format: format
        )
        await install(plan, for: display)
    }

    func removeOverride(for display: ConnectedDisplay) async {
        guard beginAction(for: display) else { return }
        statusMessage = String(localized: "Waiting for administrator authorization…")
        let result = await hidpi.removeOverride(for: display)
        finish(
            result: result.map { outcome -> String in
                if outcome.needsReconnect {
                    return String(localized: "Removed the HiDPI override for this display model. Disconnect and reconnect the display, or reboot, to finish reverting.")
                }
                return String(localized: "Removed the HiDPI override for this display model. macOS re-enumerated its modes.")
            }
        )
    }

    func inspectOverride(for display: ConnectedDisplay) -> OverrideFileState {
        hidpi.overrideState(for: display)
    }

    func availableHiddenMode(for display: ConnectedDisplay) -> ModeDescriptor? {
        guard let current = display.currentMode, !current.isHiDPI else { return nil }
        return hidpi.hiddenMode(matching: current, among: display.hiddenHiDPIModes)
    }

    func canSoftReconnect() -> Bool {
        hidpi.canSoftReconnect()
    }

    func clearMessages() {
        statusMessage = nil
        errorMessage = nil
    }

    func nativeLogicalSize(for display: ConnectedDisplay) -> LogicalResolution? {
        HiDPIOverride.nativeLogicalSize(from: display.modes)
    }

    private func install(_ plan: HiDPIOverridePlan, for display: ConnectedDisplay) async {
        guard beginAction(for: display) else { return }
        statusMessage = String(localized: "Waiting for administrator authorization…")
        let result = await hidpi.install(plan, for: display.displayID)
        finish(
            result: result.map { outcome -> String in
                let summary = String(localized: "Wrote the HiDPI override for vendor \(display.identity.vendor) product \(display.identity.model). Modes: \(outcome.modeCountBefore) to \(outcome.modeCountAfter).")
                if outcome.needsReconnect {
                    return summary + " " + String(localized: "Disconnect and reconnect the display, or reboot, to apply it.")
                }
                return summary
            }
        )
    }

    private func beginAction(for display: ConnectedDisplay) -> Bool {
        guard !isBusy else { return false }
        busyDisplayID = display.displayID
        statusMessage = nil
        errorMessage = nil
        return true
    }

    private func finish(result: Result<String, DisplayModeApplyError>) {
        switch result {
        case .success(let message):
            statusMessage = message
        case .failure(let error):
            errorMessage = error.localizedDescription
        }
        busyDisplayID = nil
        actionGeneration += 1
        onDisplaysChanged()
    }

    private func finish(result: Result<String, HiDPIError>) {
        switch result {
        case .success(let message):
            statusMessage = message
        case .failure(let error):
            errorMessage = error.localizedDescription
        }
        busyDisplayID = nil
        actionGeneration += 1
        onDisplaysChanged()
    }
}
