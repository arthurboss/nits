import CoreGraphics
import Foundation
import NitsCore

public struct HiDPIInstallOutcome: Sendable, Equatable {
    public var before: OverrideFileState
    public var after: OverrideFileState
    public var modeCountBefore: Int
    public var modeCountAfter: Int
    public var reconnected: Bool
    public var needsReconnect: Bool
}

public struct HiDPIRemovalOutcome: Sendable, Equatable {
    public var removed: OverrideFileState
    public var modeCountBefore: Int
    public var modeCountAfter: Int
    public var reconnected: Bool
    public var needsReconnect: Bool
}

public enum HiDPIError: LocalizedError, Equatable, Sendable {
    case planning(OverridePlistError)
    case install(RootInstallerError)
    case nativeModeUnavailable
    case unexpected(String)

    public var errorDescription: String? {
        switch self {
        case .planning(let error):
            return error.localizedDescription
        case .install(let error):
            return error.localizedDescription
        case .nativeModeUnavailable:
            return "Could not determine the display's native resolution."
        case .unexpected(let message):
            return message
        }
    }
}

/// HiDPI support: applies hidden modes WindowServer already generated without
/// root, and manages a persistent `scale-resolutions` override that macOS reads
/// after a soft reconnect (one administrator prompt per display model). The
/// soft-reconnect sequence is informed by Crisp (MIT).
@MainActor
public final class HiDPIService {
    private let installer = RootInstaller()

    /// Wired by the composition root. A mode transaction and the soft reconnect
    /// that follows an override must not run while DDC/I2C traffic is in flight.
    public var ddcQuiesce: (@MainActor () async -> Void)?
    public var ddcResume: (@MainActor () -> Void)?

    public init() {}

    public func overrideState(for display: ConnectedDisplay) -> OverrideFileState {
        installer.inspect(
            vendor: display.identity.vendor,
            product: display.identity.model
        )
    }

    /// The hidden HiDPI twin of `mode`, if WindowServer already offers one.
    public func hiddenMode(
        matching mode: ModeDescriptor,
        among hiddenModes: [ModeDescriptor]
    ) -> ModeDescriptor? {
        let request = ModeMatchRequest(
            width: mode.width,
            height: mode.height,
            pixelWidth: mode.width * 2,
            pixelHeight: mode.height * 2,
            refreshRate: mode.refreshRate
        )
        return ModeMatcher.match(request, in: hiddenModes)
    }

    public func applyHiddenHiDPIMode(
        _ mode: ModeDescriptor,
        to displayID: CGDirectDisplayID
    ) async -> Result<Void, DisplayModeApplyError> {
        await ddcQuiesce?()
        defer { ddcResume?() }
        return await DisplayModeApplier.apply(mode, to: displayID, scope: .permanently)
    }

    public func install(
        _ plan: HiDPIOverridePlan,
        for displayID: CGDirectDisplayID
    ) async -> Result<HiDPIInstallOutcome, HiDPIError> {
        let data: Data
        do {
            data = try plan.plistData()
        } catch let error as OverridePlistError {
            return .failure(.planning(error))
        } catch {
            return .failure(.unexpected(error.localizedDescription))
        }

        let modesBefore = modeCount(for: displayID)
        let installed: OverrideInstallResult
        do {
            installed = try await installer.install(
                vendor: plan.vendor,
                product: plan.product,
                plistData: data
            )
        } catch let error as RootInstallerError {
            return .failure(.install(error))
        } catch {
            return .failure(.unexpected(error.localizedDescription))
        }

        let reconnected = await softReconnect(displayID: displayID)
        let modesAfter = modeCount(for: displayID)
        return .success(
            HiDPIInstallOutcome(
                before: installed.before,
                after: installed.after,
                modeCountBefore: modesBefore,
                modeCountAfter: modesAfter,
                reconnected: reconnected,
                needsReconnect: !reconnected
            )
        )
    }

    public func removeOverride(
        for display: ConnectedDisplay
    ) async -> Result<HiDPIRemovalOutcome, HiDPIError> {
        let displayID = display.displayID
        let modesBefore = modeCount(for: displayID)
        let removed = overrideState(for: display)
        do {
            try await installer.remove(
                vendor: display.identity.vendor,
                product: display.identity.model
            )
        } catch let error as RootInstallerError {
            return .failure(.install(error))
        } catch {
            return .failure(.unexpected(error.localizedDescription))
        }

        let reconnected = await softReconnect(displayID: displayID)
        let modesAfter = modeCount(for: displayID)
        return .success(
            HiDPIRemovalOutcome(
                removed: removed,
                modeCountBefore: modesBefore,
                modeCountAfter: modesAfter,
                reconnected: reconnected,
                needsReconnect: !reconnected
            )
        )
    }

    public func canSoftReconnect() -> Bool {
        #if arch(arm64)
        SkyLightDisplayEnabled.shared.isAvailable && activeDisplayCount() >= 2
        #else
        false
        #endif
    }

    // MARK: - Soft reconnect

    /// Disables and re-enables the framebuffer so macOS re-reads the override
    /// and re-enumerates modes. Refuses to blink the last active display,
    /// because a portable would enter clamshell sleep.
    private func softReconnect(displayID: CGDirectDisplayID) async -> Bool {
        #if arch(arm64)
        guard SkyLightDisplayEnabled.shared.isAvailable,
              DisplayAPI.onlineDisplayIDs().contains(displayID),
              activeDisplayCount() >= 2
        else { return false }

        await ddcQuiesce?()
        defer { ddcResume?() }

        let previousMode = DisplayAPI.currentMode(for: displayID)
        guard await setEnabled(false, displayID: displayID) else { return false }
        _ = await waitFor(displayID: displayID, online: false, timeout: 2.0)

        for _ in 0..<3 {
            _ = await setEnabled(true, displayID: displayID)
            if await waitFor(displayID: displayID, online: true, timeout: 4.0) {
                if let previousMode {
                    await restore(previousMode, on: displayID)
                }
                return true
            }
            try? await Task.sleep(nanoseconds: 300_000_000)
        }
        return false
        #else
        return false
        #endif
    }

    private func setEnabled(_ enabled: Bool, displayID: CGDirectDisplayID) async -> Bool {
        let outcome = await CGTransaction.run(scope: .permanently) { configuration in
            SkyLightDisplayEnabled.shared.setEnabled(
                enabled,
                displayID: displayID,
                config: configuration
            )
        }
        return outcome == .success
    }

    private func restore(_ previous: ModeDescriptor, on displayID: CGDirectDisplayID) async {
        let modes = DisplayAPI.modes(for: displayID)
        guard let match = ModeMatcher.match(ModeMatchRequest(from: previous), in: modes) else {
            return
        }
        if let current = DisplayAPI.currentMode(for: displayID), current == match {
            return
        }
        _ = await DisplayModeApplier.apply(match, to: displayID, scope: .forSession)
    }

    private func waitFor(
        displayID: CGDirectDisplayID,
        online shouldBeOnline: Bool,
        timeout: TimeInterval
    ) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if DisplayAPI.onlineDisplayIDs().contains(displayID) == shouldBeOnline {
                return true
            }
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
        return DisplayAPI.onlineDisplayIDs().contains(displayID) == shouldBeOnline
    }

    private func modeCount(for displayID: CGDirectDisplayID) -> Int {
        DisplayAPI.modes(for: displayID).count
    }

    private func activeDisplayCount() -> Int {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success else { return 0 }
        return Int(count)
    }
}
