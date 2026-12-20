import CoreGraphics
import Foundation

/// Debounced wrapper around `CGDisplayRegisterReconfigurationCallback`.
public final class DisplayConfigurationMonitor: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.arthurboss.nits.display-configuration")
    private let debounce: TimeInterval
    private let onChange: @MainActor @Sendable () -> Void
    private var pendingWorkItem: DispatchWorkItem?
    private var isRegistered = false

    public init(debounce: TimeInterval = 0.4, onChange: @escaping @MainActor @Sendable () -> Void) {
        self.debounce = debounce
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

    fileprivate func handleChange(_ flags: CGDisplayChangeSummaryFlags) {
        guard !flags.contains(.beginConfigurationFlag) else { return }
        queue.async { [weak self] in
            guard let self else { return }
            self.pendingWorkItem?.cancel()
            let workItem = DispatchWorkItem { [weak self] in
                guard let self else { return }
                Task { @MainActor in
                    self.onChange()
                }
            }
            self.pendingWorkItem = workItem
            self.queue.asyncAfter(deadline: .now() + self.debounce, execute: workItem)
        }
    }
}

private func displayReconfigurationCallback(
    _ display: CGDirectDisplayID,
    _ flags: CGDisplayChangeSummaryFlags,
    _ userInfo: UnsafeMutableRawPointer?
) {
    guard let userInfo else { return }
    let monitor = Unmanaged<DisplayConfigurationMonitor>.fromOpaque(userInfo).takeUnretainedValue()
    monitor.handleChange(flags)
}
