import Testing
@testable import NitsCore

@Suite("Reconfiguration debounce")
struct ReconfigDebouncerTests {
    @Test("A burst fires once, after the quiet interval")
    func coalescesBurst() {
        var debouncer = ReconfigDebouncer(debounce: 0.4)
        debouncer.noteEvent(at: 0.0)
        debouncer.noteEvent(at: 0.2)
        debouncer.noteEvent(at: 0.35)

        let beforeQuiet = debouncer.takeDue(at: 0.74)
        let atQuiet = debouncer.takeDue(at: 0.75)
        let afterwards = debouncer.takeDue(at: 10)
        #expect(!beforeQuiet)
        #expect(atQuiet)
        #expect(!afterwards)
    }

    @Test("Cancelling drops the pending reaction")
    func cancelDropsPending() {
        var debouncer = ReconfigDebouncer(debounce: 0.4)
        debouncer.noteEvent(at: 1)
        debouncer.cancel()
        let due = debouncer.takeDue(at: 2)
        #expect(!debouncer.isPending(at: 1.1))
        #expect(!due)
    }

    @Test("A never-noted debouncer never fires")
    func idleNeverFires() {
        var debouncer = ReconfigDebouncer(debounce: 0.4)
        let due = debouncer.takeDue(at: 100)
        #expect(!due)
    }

    @Test("Begin-only callbacks are ignored; end callbacks react")
    func actionableChanges() {
        let empty = Set<DisplayConfigurationChange>()
        #expect(!ConfigurationEventPolicy.shouldReact(to: empty))
        #expect(ConfigurationEventPolicy.shouldReact(to: [.added]))
        #expect(ConfigurationEventPolicy.shouldReact(to: [.removed]))
        #expect(ConfigurationEventPolicy.shouldReact(to: [.enabled]))
        #expect(ConfigurationEventPolicy.shouldReact(to: [.disabled]))
        #expect(ConfigurationEventPolicy.shouldReact(to: [.moved]))
        #expect(ConfigurationEventPolicy.shouldReact(to: [.modeChanged]))
    }

    @Test("Retry policy is bounded")
    func retryPolicyIsBounded() {
        #expect(ReconfigurationRetryPolicy.standard.attempts == 3)
        #expect(ReconfigurationRetryPolicy.standard.interval * Double(ReconfigurationRetryPolicy.standard.attempts - 1) <= 5)
        #expect(ReconfigurationRetryPolicy.standard.commitTimeout == 10)
    }
}
