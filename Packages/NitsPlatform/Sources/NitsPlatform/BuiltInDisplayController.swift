import AppKit
import CoreGraphics
import Darwin
import Foundation
import NitsCore
import Observation
import os

public enum BuiltInDisplayError: Error, Equatable, Sendable, LocalizedError {
    case unsupportedPlatform
    case blocked(BuiltInDisplayBlockReason)
    case transaction(DisplayTransactionError)
    case busy

    public var errorDescription: String? {
        switch self {
        case .unsupportedPlatform:
            return "Turning off the built-in display requires an Apple Silicon Mac."
        case .blocked(let reason):
            return reason.message
        case .transaction(let error):
            return error.localizedDescription
        case .busy:
            return "Another display change is still in progress."
        }
    }
}

/// Manual toggle and automatic rule for turning the built-in display off while the
/// lid is open, using the private SkyLight enable bit inside a CoreGraphics
/// transaction.
///
/// Safety rails, in order: Apple Silicon only; never fewer than two physical active
/// displays; never the last display; AirPlay, Sidecar, DisplayLink and virtual
/// displays are ignored by the automatic rule; nothing runs while displays sleep;
/// mirror sets are broken before the transaction; the built-in is restored on quit,
/// when the external leaves, and after wake.
@MainActor
@Observable
public final class BuiltInDisplayController {
    public private(set) var autoTurnOffBuiltIn: Bool
    public private(set) var parkedRecord: ParkedBuiltInRecord?
    public private(set) var isBuiltInDisabled = false
    public private(set) var lastError: String?
    public private(set) var isApplying = false
    public private(set) var presence: [DisplayPresence] = []
    public let isSupported: Bool
    public let caution: BuiltInDisplayCaution

    /// Wired by the composition root so this controller stays free of DDC
    /// dependencies. Quiesce before a display transaction, resume after it.
    @ObservationIgnored public var ddcQuiesce: (@MainActor () async -> Void)?
    @ObservationIgnored public var ddcResume: (@MainActor () -> Void)?
    @ObservationIgnored public var ddcQuiesceBlocking: (@MainActor () -> Void)?

    private let defaults: UserDefaults
    private let shim: SkyLightDisplayEnabled
    private let autoKey = "Nits.builtIn.autoTurnOff"
    private let parkedKey = "Nits.builtIn.parkedRecord"
    private let displayIDKey = "Nits.builtIn.displayID"
    private var observers: [NSObjectProtocol] = []
    private var screensAsleep = false
    private var standDownUntilUndock = false
    private var knownBuiltInID: CGDirectDisplayID?
    @ObservationIgnored private let log = Logger(subsystem: "com.arthurboss.nits", category: "builtin")

    public init(
        defaults: UserDefaults = .standard,
        shim: SkyLightDisplayEnabled = .shared,
        modelIdentifier: String? = nil
    ) {
        self.defaults = defaults
        self.shim = shim
        self.autoTurnOffBuiltIn = defaults.bool(forKey: autoKey)
        self.parkedRecord = defaults.data(forKey: parkedKey).flatMap {
            try? JSONDecoder().decode(ParkedBuiltInRecord.self, from: $0)
        }
        #if arch(arm64)
        self.isSupported = true
        #else
        self.isSupported = false
        #endif
        self.caution = MacHardwareRisk.caution(
            forModelIdentifier: modelIdentifier ?? Self.currentModelIdentifier()
        )
        let persistedID = defaults.integer(forKey: displayIDKey)
        self.knownBuiltInID = persistedID > 0 ? CGDirectDisplayID(persistedID) : nil
        observeSleepAndWake()
        refreshPresence()
    }

    public var canToggle: Bool { isSupported && shim.isAvailable }

    /// The built-in is off and Nits is holding it parked. Falls back to its own
    /// memory when the WindowServer omits the display from every list.
    public var isBuiltInParked: Bool {
        if let builtIn = presence.first(where: { $0.kind == .builtIn }) {
            return !builtIn.isOnline
        }
        return knownBuiltInID != nil || parkedRecord != nil
    }

    /// Whether the off action is available right now. Read by the UI so it never
    /// offers a toggle that the safety rules would block. Turning the built-in
    /// back on stays possible regardless of the external display.
    public var canDisableBuiltIn: Bool {
        !isApplying && BuiltInDisplayRules.canDisable(
            displays: presence,
            supportsDisabling: canToggle,
            displaysAsleep: screensAsleep
        )
    }

    /// Why the off action is unavailable right now, or nil when it is available
    /// (or the transient `isApplying` state holds it shut).
    public var disableBlockedReason: BuiltInDisplayBlockReason? {
        if screensAsleep { return .displaysAsleep }
        return BuiltInDisplayRules.disableBlocker(
            displays: presence,
            supportsDisabling: canToggle
        )
    }

    public func start() {
        refreshPresence()
        evaluate()
    }

    public func stop() {
        let center = NSWorkspace.shared.notificationCenter
        for observer in observers {
            center.removeObserver(observer)
        }
        observers.removeAll()
    }

    public func refresh() {
        refreshPresence()
    }

    public func setAutoTurnOffBuiltIn(_ enabled: Bool) {
        autoTurnOffBuiltIn = enabled
        defaults.set(enabled, forKey: autoKey)
        if enabled {
            setParkedRecord(nil)
            standDownUntilUndock = false
            evaluate()
        }
    }

    @discardableResult
    public func toggleBuiltIn() async -> Result<Void, BuiltInDisplayError> {
        guard canToggle else { return .failure(.unsupportedPlatform) }
        guard !screensAsleep else { return .failure(.blocked(.displaysAsleep)) }
        refreshPresence()
        switch BuiltInDisplayRules.manualAction(displays: presence, supportsDisabling: canToggle) {
        case .disable(let displayID):
            return await disableBuiltIn(displayID, scope: .permanently)
        case .enable(let displayID):
            return await enableBuiltIn(displayID, scope: .permanently, userInitiated: true)
        case .blocked(let reason):
            lastError = reason.message
            return .failure(.blocked(reason))
        case .none:
            refreshPresence()
            return .success(())
        }
    }

    /// Applies the automatic rule after a reconfiguration, at launch and at wake.
    public func evaluate() {
        guard canToggle, !isApplying else { return }
        refreshPresence()
        log.notice("evaluate asleep=\(self.screensAsleep, privacy: .public) standDown=\(self.standDownUntilUndock, privacy: .public) parked=\(self.parkedRecord != nil, privacy: .public) auto=\(self.autoTurnOffBuiltIn, privacy: .public) knownBuiltIn=\(self.knownBuiltInID ?? 0, privacy: .public) presence=\(self.presenceSummary, privacy: .public)")
        // Unplugging the external that justified the off leaves no display at all,
        // which macOS can report as displays asleep. That is the state the restore
        // below exists to undo, so it must not hold the rule shut.
        guard !screensAsleep || BuiltInDisplayRules.isLoneParkedBuiltIn(presence) else {
            log.notice("evaluate held: displays reported asleep without a lone parked built-in")
            return
        }

        if standDownUntilUndock {
            let externals = BuiltInDisplayRules.activePhysicalExternals(presence)
            if externals.isEmpty {
                standDownUntilUndock = false
            } else {
                log.notice("evaluate held: standing down until the external unplugs")
                return
            }
        }

        let action = BuiltInDisplayRules.autoAction(
            displays: presence,
            autoTurnOffEnabled: autoTurnOffBuiltIn,
            parked: parkedRecord,
            supportsDisabling: canToggle
        )
        log.notice("evaluate action=\(String(describing: action), privacy: .public)")
        switch action {
        case .disable(let displayID):
            Task { [weak self] in
                _ = await self?.disableBuiltIn(displayID, scope: .forSession)
            }
        case .enable(let displayID):
            // Always write the permanent configuration on restore: a `.forSession`
            // enable is overwritten by the permanent configuration on the next
            // reconfiguration, and the unplug that triggers this restore is itself
            // a reconfiguration.
            Task { [weak self] in
                _ = await self?.enableBuiltIn(displayID, scope: .permanently, userInitiated: false)
            }
        case .none, .blocked:
            break
        }
    }

    /// Restores the built-in before the app exits. The transaction is bounded so a
    /// wedged WindowServer cannot hang termination forever.
    public func prepareForTermination() {
        guard isBuiltInDisabled, canToggle else { return }
        refreshPresence()
        guard let displayID = presence.first(where: { $0.kind == .builtIn })?.displayID
            ?? knownBuiltInID
        else { return }
        ddcQuiesceBlocking?()
        _ = Self.setEnabledBlocking(
            true,
            displayID: displayID,
            scope: .permanently,
            breakMirrors: false,
            shim: shim
        )
        ddcResume?()
        isBuiltInDisabled = false
    }

    // MARK: - State

    private func refreshPresence() {
        let snapshot = DisplayPresenceCollector.snapshot(shim: shim)
        // On a stale id `CGDisplayIsBuiltin` can answer false, and a SkyLight-
        // disabled panel can disappear from every display list. Fall back to the
        // id and key remembered when the panel was last seen so a parked built-in
        // is never lost exactly when it has to be brought back.
        let fallbackKey = parkedRecord?.builtInKey ?? "builtin:\(knownBuiltInID ?? 0)"
        presence = BuiltInDisplayRules.ensuringBuiltInPresence(
            snapshot,
            knownBuiltInID: knownBuiltInID,
            persistenceKey: fallbackKey
        )
        if let builtIn = presence.first(where: { $0.kind == .builtIn }) {
            knownBuiltInID = builtIn.displayID
            defaults.set(Int(builtIn.displayID), forKey: displayIDKey)
            isBuiltInDisabled = !builtIn.isOnline
        } else {
            isBuiltInDisabled = false
        }
        log.debug("presence knownBuiltIn=\(self.knownBuiltInID ?? 0, privacy: .public) disabled=\(self.isBuiltInDisabled, privacy: .public) parked=\((self.parkedRecord?.companionKeys.count ?? 0), privacy: .public) entries=\(self.presenceSummary, privacy: .public)")
    }

    private var presenceSummary: String {
        presence.map { display in
            "\(display.displayID):\(display.kind.rawValue):on=\(display.isOnline ? 1 : 0):act=\(display.isActive ? 1 : 0):slp=\(display.isAsleep ? 1 : 0)"
        }.joined(separator: ",")
    }

    private func setParkedRecord(_ record: ParkedBuiltInRecord?) {
        parkedRecord = record
        if let record, let data = try? JSONEncoder().encode(record) {
            defaults.set(data, forKey: parkedKey)
        } else {
            defaults.removeObject(forKey: parkedKey)
        }
    }

    private func observeSleepAndWake() {
        let center = NSWorkspace.shared.notificationCenter
        let wakes = [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification]
        for name in wakes {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.screensAsleep = false
                    self.evaluate()
                }
            })
        }
        let sleeps = [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification]
        for name in sleeps {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.screensAsleep = true
                }
            })
        }
        let online = DisplayAPI.onlineDisplayIDs()
        screensAsleep = !online.isEmpty && online.allSatisfy { CGDisplayIsAsleep($0) != 0 }
    }

    // MARK: - Toggle

    private func disableBuiltIn(
        _ displayID: CGDirectDisplayID,
        scope: CGConfigureOption
    ) async -> Result<Void, BuiltInDisplayError> {
        guard !isApplying else { return .failure(.busy) }
        isApplying = true
        await ddcQuiesce?()
        let result = await Self.setEnabled(
            false,
            displayID: displayID,
            scope: scope,
            breakMirrors: true,
            shim: shim
        )
        ddcResume?()
        isApplying = false

        switch result {
        case .success:
            knownBuiltInID = displayID
            if let record = BuiltInDisplayRules.parkedRecord(
                afterDisablingBuiltIn: presence,
                existing: parkedRecord
            ) {
                setParkedRecord(record)
            }
            refreshPresence()
            lastError = nil
            log.notice("disable built-in id=\(displayID, privacy: .public) scope=\(self.scopeName(scope), privacy: .public) succeeded")
            return .success(())
        case .failure(let error):
            lastError = error.localizedDescription
            refreshPresence()
            log.notice("disable built-in id=\(displayID, privacy: .public) scope=\(self.scopeName(scope), privacy: .public) failed=\(error.localizedDescription, privacy: .public)")
            return .failure(.transaction(error))
        }
    }

    private func enableBuiltIn(
        _ displayID: CGDirectDisplayID,
        scope: CGConfigureOption,
        userInitiated: Bool
    ) async -> Result<Void, BuiltInDisplayError> {
        guard !isApplying else { return .failure(.busy) }
        isApplying = true
        await ddcQuiesce?()
        var result = await Self.setEnabled(
            true,
            displayID: displayID,
            scope: scope,
            breakMirrors: false,
            shim: shim
        )
        if case .failure = result {
            // Last resort: macOS keeps a permanent configuration it can restore.
            CGRestorePermanentDisplayConfiguration()
            result = await Self.setEnabled(
                true,
                displayID: displayID,
                scope: .permanently,
                breakMirrors: false,
                shim: shim
            )
        }
        ddcResume?()
        isApplying = false

        switch result {
        case .success:
            if userInitiated {
                setParkedRecord(nil)
                standDownUntilUndock = autoTurnOffBuiltIn
            }
            refreshPresence()
            lastError = nil
            log.notice("enable built-in id=\(displayID, privacy: .public) scope=\(self.scopeName(scope), privacy: .public) user=\(userInitiated, privacy: .public) succeeded")
            return .success(())
        case .failure(let error):
            lastError = error.localizedDescription
            refreshPresence()
            log.notice("enable built-in id=\(displayID, privacy: .public) scope=\(self.scopeName(scope), privacy: .public) user=\(userInitiated, privacy: .public) failed=\(error.localizedDescription, privacy: .public)")
            return .failure(.transaction(error))
        }
    }

    private func scopeName(_ scope: CGConfigureOption) -> String {
        scope.contains(.permanently) ? "permanent" : "session"
    }

    /// No DDC/I2C traffic may run while this transaction is in flight: a pending
    /// I2C read on the DCP can block WindowServer's enable for seconds. Callers
    /// park the DDC service through `ddcQuiesce` around this call.
    nonisolated private static func setEnabled(
        _ enabled: Bool,
        displayID: CGDirectDisplayID,
        scope: CGConfigureOption,
        breakMirrors: Bool,
        shim: SkyLightDisplayEnabled
    ) async -> Result<Void, DisplayTransactionError> {
        let shim = shim
        return await DisplayTransaction.run(
            seconds: DisplayTransaction.defaultTimeout,
            fallback: .failure(.timedOut)
        ) {
            performToggle(
                enabled,
                displayID: displayID,
                scope: scope,
                breakMirrors: breakMirrors,
                shim: shim
            )
        }
    }

    nonisolated private static func setEnabledBlocking(
        _ enabled: Bool,
        displayID: CGDirectDisplayID,
        scope: CGConfigureOption,
        breakMirrors: Bool,
        shim: SkyLightDisplayEnabled
    ) -> Result<Void, DisplayTransactionError> {
        let resultBox = BlockingResult()
        let semaphore = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInitiated).async {
            resultBox.set(performToggle(
                enabled,
                displayID: displayID,
                scope: scope,
                breakMirrors: breakMirrors,
                shim: shim
            ))
            semaphore.signal()
        }
        _ = semaphore.wait(timeout: .now() + 3)
        return resultBox.value ?? .failure(.timedOut)
    }

    nonisolated private static func performToggle(
        _ enabled: Bool,
        displayID: CGDirectDisplayID,
        scope: CGConfigureOption,
        breakMirrors: Bool,
        shim: SkyLightDisplayEnabled
    ) -> Result<Void, DisplayTransactionError> {
        DisplayTransaction.perform(scope: scope) { config in
            if breakMirrors {
                breakMirrorSets(in: config)
            }
            let error = shim.setEnabled(enabled, displayID: displayID, config: config)
            return error == .success ? nil : error.rawValue
        }
    }

    nonisolated private static func breakMirrorSets(in config: CGDisplayConfigRef) {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else {
            return
        }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &ids, &count) == .success else {
            return
        }
        for displayID in ids.prefix(Int(count))
        where CGDisplayMirrorsDisplay(displayID) != kCGNullDirectDisplay {
            _ = CGConfigureDisplayMirrorOfDisplay(config, displayID, kCGNullDirectDisplay)
        }
    }

    nonisolated private static func currentModelIdentifier() -> String {
        var size = 0
        guard sysctlbyname("hw.model", nil, &size, nil, 0) == 0, size > 0 else {
            return ""
        }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname("hw.model", &buffer, &size, nil, 0) == 0 else {
            return ""
        }
        let bytes = buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self)
    }
}

private final class BlockingResult: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Result<Void, DisplayTransactionError>?

    var value: Result<Void, DisplayTransactionError>? {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }

    func set(_ value: Result<Void, DisplayTransactionError>) {
        lock.lock()
        stored = value
        lock.unlock()
    }
}
