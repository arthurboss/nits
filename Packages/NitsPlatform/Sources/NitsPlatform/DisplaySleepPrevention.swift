import Foundation
import IOKit.pwr_mgt
import Observation

/// Abstraction over the IOKit power assertion used to keep the display awake.
/// Tests inject a recorder instead of touching the real power manager.
public struct DisplaySleepAssertion {
    public var create: @MainActor (String) -> IOPMAssertionID?
    public var release: @MainActor (IOPMAssertionID) -> Void

    public init(
        create: @escaping @MainActor (String) -> IOPMAssertionID?,
        release: @escaping @MainActor (IOPMAssertionID) -> Void
    ) {
        self.create = create
        self.release = release
    }

    @MainActor public static let system = DisplaySleepAssertion(
        create: { name in
            var id: IOPMAssertionID = 0
            let result = IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                name as CFString,
                &id
            )
            return result == kIOReturnSuccess ? id : nil
        },
        release: { id in
            IOPMAssertionRelease(id)
        }
    )
}

/// Keeps the display awake from idle sleep while the user has the option on.
///
/// The preference is persisted, so an enabled display follows the app across
/// launches and updates. The power assertion is held only while the app is
/// running: `start()` re-creates it from the saved preference,
/// `stop()` releases it.
@MainActor
@Observable
public final class DisplaySleepPrevention {
    public static let settingKey = "Nits.preventDisplaySleep.enabled"
    public static let assertionName = "Nits is keeping the display awake"

    public private(set) var isEnabled: Bool
    public private(set) var statusMessage: String?

    public var isActive: Bool { assertionID != nil }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let assertion: DisplaySleepAssertion
    @ObservationIgnored private var assertionID: IOPMAssertionID?
    @ObservationIgnored private var isRunning = false

    public init(
        defaults: UserDefaults = .standard,
        assertion: DisplaySleepAssertion = .system
    ) {
        self.defaults = defaults
        self.assertion = assertion
        self.isEnabled = defaults.bool(forKey: Self.settingKey)
    }

    /// Applies the persisted preference when the app starts. A failed assertion
    /// leaves the option off rather than showing an enabled state that is not
    /// actually keeping the display awake.
    public func start() {
        guard !isRunning else { return }
        isRunning = true
        applyRequestedState()
    }

    /// Releases the assertion when the app quits and keeps the preference.
    public func stop() {
        isRunning = false
        releaseAssertion()
    }

    public func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        isEnabled = enabled
        defaults.set(enabled, forKey: Self.settingKey)
        guard isRunning else { return }
        applyRequestedState()
    }

    private func applyRequestedState() {
        if isEnabled {
            acquireAssertion()
        } else {
            releaseAssertion()
            statusMessage = nil
        }
    }

    private func acquireAssertion() {
        guard assertionID == nil else { return }
        guard let id = assertion.create(Self.assertionName) else {
            isEnabled = false
            defaults.set(false, forKey: Self.settingKey)
            statusMessage = "Nits could not keep the display awake."
            return
        }
        assertionID = id
        statusMessage = nil
    }

    private func releaseAssertion() {
        guard let id = assertionID else { return }
        assertion.release(id)
        assertionID = nil
    }
}
