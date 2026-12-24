import CoreGraphics
import Foundation
import NitsCore
import os

/// Policy for turning a burst of reconfiguration callbacks into one debounced action.
public struct DisplayConfigurationMonitorPolicy: Sendable {
    public var debounce: TimeInterval
    /// A slower monitor (DisplayLink, DSC renegotiation) often emits a second burst
    /// right after the first settles; wait longer then.
    public var slowDebounce: TimeInterval
    public var slowThreshold: TimeInterval
    public var retry: ReconfigurationRetryPolicy

    public init(
        debounce: TimeInterval = 0.4,
        retry: ReconfigurationRetryPolicy = .standard
    ) {
        self.debounce = debounce
        self.slowDebounce = max(debounce * 1.75, debounce + 0.35)
        self.slowThreshold = 1.0
        self.retry = retry
    }
}

/// Debounced wrapper around `CGDisplayRegisterReconfigurationCallback`.
///
/// Begin-configuration callbacks are ignored. End callbacks that add, enable,
/// remove, disable, move or change a mode are coalesced on a background queue, then
/// a bounded check confirms the display set is usable before `onChange` runs.
/// Events caused by this app's own transactions are dropped through `isApplying`.
public final class DisplayConfigurationMonitor: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.arthurboss.nits.display-configuration")
    private let policy: DisplayConfigurationMonitorPolicy
    private let isApplying: @MainActor @Sendable () -> Bool
    private let validate: @MainActor @Sendable () -> Bool
    private let onChange: @MainActor @Sendable () -> Void

    private var pendingWorkItem: DispatchWorkItem?
    private var isRegistered = false
    private let stateLock = NSLock()
    private var lastFired: DispatchTime?
    private let log = Logger(subsystem: "com.arthurboss.nits", category: "display")

    public init(
        debounce: TimeInterval = 0.4,
        retryPolicy: ReconfigurationRetryPolicy = .standard,
        isApplying: @escaping @MainActor @Sendable () -> Bool = { false },
        validate: @escaping @MainActor @Sendable () -> Bool = { true },
        onChange: @escaping @MainActor @Sendable () -> Void
    ) {
        self.policy = DisplayConfigurationMonitorPolicy(debounce: debounce, retry: retryPolicy)
        self.isApplying = isApplying
        self.validate = validate
        self.onChange = onChange
        register()
    }

    deinit {
        if isRegistered {
            CGDisplayRemoveReconfigurationCallback(
                displayReconfigurationCallback,
                Unmanaged.passUnretained(self).toOpaque()
            )
        }
    }

    public var isObserving: Bool { isRegistered }

    private func register() {
        let result = CGDisplayRegisterReconfigurationCallback(
            displayReconfigurationCallback,
            Unmanaged.passUnretained(self).toOpaque()
        )
        isRegistered = result == .success
    }

    fileprivate func handleChange(
        _ display: CGDirectDisplayID,
        _ flags: CGDisplayChangeSummaryFlags
    ) {
        let changes = Self.changes(from: flags)
        log.debug("reconfig id=\(display, privacy: .public) flags=\(flags.rawValue, privacy: .public) changes=\(changes.map(\.rawValue).sorted().joined(separator: ","), privacy: .public)")
        guard ConfigurationEventPolicy.shouldReact(to: changes) else { return }

        queue.async { [weak self] in
            guard let self else { return }
            self.pendingWorkItem?.cancel()
            let workItem = DispatchWorkItem { [weak self] in
                self?.fire()
            }
            self.pendingWorkItem = workItem
            self.queue.asyncAfter(deadline: .now() + self.effectiveDebounce(), execute: workItem)
        }
    }

    private func effectiveDebounce() -> TimeInterval {
        stateLock.lock()
        defer { stateLock.unlock() }
        guard let lastFired else { return policy.debounce }
        let elapsed = Double(DispatchTime.now().uptimeNanoseconds - lastFired.uptimeNanoseconds) / 1_000_000_000
        return elapsed < policy.slowThreshold ? policy.slowDebounce : policy.debounce
    }

    private func fire() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            guard !self.isApplying() else {
                self.log.notice("reconfig fire skipped: a display transaction is in flight")
                return
            }

            for attempt in 0..<self.policy.retry.attempts {
                if self.validate() {
                    self.log.notice("reconfig fire validated attempt=\(attempt, privacy: .public); reacting")
                    self.markFired()
                    self.onChange()
                    return
                }
                self.log.debug("reconfig fire not ready attempt=\(attempt, privacy: .public)")
                guard attempt < self.policy.retry.attempts - 1 else { return }
                try? await Task.sleep(nanoseconds: UInt64(self.policy.retry.interval * 1_000_000_000))
            }
        }
    }

    private func markFired() {
        stateLock.lock()
        lastFired = .now()
        stateLock.unlock()
    }

    private static func changes(
        from flags: CGDisplayChangeSummaryFlags
    ) -> Set<DisplayConfigurationChange> {
        var changes: Set<DisplayConfigurationChange> = []
        if flags.contains(.addFlag) { changes.insert(.added) }
        if flags.contains(.removeFlag) { changes.insert(.removed) }
        if flags.contains(.enabledFlag) { changes.insert(.enabled) }
        if flags.contains(.disabledFlag) { changes.insert(.disabled) }
        if flags.contains(.movedFlag) { changes.insert(.moved) }
        if flags.contains(.setModeFlag) { changes.insert(.modeChanged) }
        if flags.contains(.setMainFlag) { changes.insert(.mainChanged) }
        return changes
    }
}

private func displayReconfigurationCallback(
    _ display: CGDirectDisplayID,
    _ flags: CGDisplayChangeSummaryFlags,
    _ userInfo: UnsafeMutableRawPointer?
) {
    guard let userInfo else { return }
    let monitor = Unmanaged<DisplayConfigurationMonitor>.fromOpaque(userInfo).takeUnretainedValue()
    monitor.handleChange(display, flags)
}
