import Foundation
import IOKit.pwr_mgt
import Testing
@testable import NitsPlatform

@Suite("Display sleep prevention")
@MainActor
struct DisplaySleepPreventionTests {
    @Test("Starting with the preference on creates one assertion")
    func startAcquiresPersistedAssertion() {
        let env = makeEnvironment(enabled: true)
        defer { env.cleanup() }
        let recorder = AssertionRecorder()
        let prevention = env.prevention(recorder)

        prevention.start()

        #expect(prevention.isEnabled)
        #expect(prevention.isActive)
        #expect(recorder.createCount == 1)
        #expect(recorder.createdNames == [DisplaySleepPrevention.assertionName])
        #expect(env.defaults.bool(forKey: DisplaySleepPrevention.settingKey))
    }

    @Test("Starting with the preference off holds no assertion")
    func startWithoutPreferenceHoldsNothing() {
        let env = makeEnvironment(enabled: false)
        defer { env.cleanup() }
        let recorder = AssertionRecorder()
        let prevention = env.prevention(recorder)

        prevention.start()

        #expect(!prevention.isEnabled)
        #expect(!prevention.isActive)
        #expect(recorder.createCount == 0)
    }

    @Test("Disabling releases the assertion and persists the choice")
    func disablingReleasesAssertion() {
        let env = makeEnvironment(enabled: true)
        defer { env.cleanup() }
        let recorder = AssertionRecorder()
        let prevention = env.prevention(recorder)
        prevention.start()

        prevention.setEnabled(false)

        #expect(!prevention.isEnabled)
        #expect(!prevention.isActive)
        #expect(recorder.releasedIDs == [1])
        #expect(!env.defaults.bool(forKey: DisplaySleepPrevention.settingKey))
    }

    @Test("Toggling on applies immediately and persists")
    func enablingAppliesImmediately() {
        let env = makeEnvironment(enabled: false)
        defer { env.cleanup() }
        let recorder = AssertionRecorder()
        let prevention = env.prevention(recorder)
        prevention.start()

        prevention.setEnabled(true)

        #expect(prevention.isEnabled)
        #expect(prevention.isActive)
        #expect(recorder.createCount == 1)
        #expect(env.defaults.bool(forKey: DisplaySleepPrevention.settingKey))
    }

    @Test("Toggling on twice creates a single assertion")
    func repeatedEnableIsIdempotent() {
        let env = makeEnvironment(enabled: false)
        defer { env.cleanup() }
        let recorder = AssertionRecorder()
        let prevention = env.prevention(recorder)
        prevention.start()

        prevention.setEnabled(true)
        prevention.setEnabled(true)

        #expect(recorder.createCount == 1)
        #expect(recorder.releasedIDs.isEmpty)
    }

    @Test("Disabling twice releases a single assertion")
    func repeatedDisableIsIdempotent() {
        let env = makeEnvironment(enabled: true)
        defer { env.cleanup() }
        let recorder = AssertionRecorder()
        let prevention = env.prevention(recorder)
        prevention.start()

        prevention.setEnabled(false)
        prevention.setEnabled(false)

        #expect(recorder.releasedIDs == [1])
    }

    @Test("A failed assertion leaves the option off with a message")
    func failedAssertionIsReported() {
        let env = makeEnvironment(enabled: true)
        defer { env.cleanup() }
        let recorder = AssertionRecorder()
        recorder.nextResult = nil
        let prevention = env.prevention(recorder)

        prevention.start()

        #expect(!prevention.isEnabled)
        #expect(!prevention.isActive)
        #expect(prevention.statusMessage != nil)
        #expect(!env.defaults.bool(forKey: DisplaySleepPrevention.settingKey))
    }

    @Test("Stopping releases the assertion and keeps the preference")
    func stoppingReleasesAndKeepsPreference() {
        let env = makeEnvironment(enabled: true)
        defer { env.cleanup() }
        let recorder = AssertionRecorder()
        let prevention = env.prevention(recorder)
        prevention.start()

        prevention.stop()

        #expect(!prevention.isActive)
        #expect(recorder.releasedIDs == [1])
        #expect(prevention.isEnabled)
        #expect(env.defaults.bool(forKey: DisplaySleepPrevention.settingKey))
    }

    @Test("Starting again after stop reacquires the assertion")
    func restartReacquiresAssertion() {
        let env = makeEnvironment(enabled: true)
        defer { env.cleanup() }
        let recorder = AssertionRecorder()
        let prevention = env.prevention(recorder)
        prevention.start()
        prevention.stop()

        prevention.start()

        #expect(prevention.isActive)
        #expect(recorder.createCount == 2)
    }

    private struct Environment {
        let suiteName: String
        let defaults: UserDefaults

        @MainActor
        func prevention(_ recorder: AssertionRecorder) -> DisplaySleepPrevention {
            DisplaySleepPrevention(
                defaults: defaults,
                assertion: recorder.assertion()
            )
        }

        func cleanup() {
            defaults.removePersistentDomain(forName: suiteName)
        }
    }

    private func makeEnvironment(enabled: Bool) -> Environment {
        let suiteName = "com.arthurboss.nits.displaySleepTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName) ?? .standard
        defaults.set(enabled, forKey: DisplaySleepPrevention.settingKey)
        return Environment(suiteName: suiteName, defaults: defaults)
    }
}

@MainActor
private final class AssertionRecorder {
    var nextResult: IOPMAssertionID? = 1
    var createCount = 0
    var createdNames: [String] = []
    var releasedIDs: [IOPMAssertionID] = []

    func assertion() -> DisplaySleepAssertion {
        DisplaySleepAssertion(
            create: { [self] name in
                createCount += 1
                createdNames.append(name)
                return nextResult
            },
            release: { [self] id in
                releasedIDs.append(id)
            }
        )
    }
}
