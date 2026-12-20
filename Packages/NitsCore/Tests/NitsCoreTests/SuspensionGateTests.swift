import Foundation
import Testing
@testable import NitsCore

@Suite("Suspension gate")
struct SuspensionGateTests {
    @Test("A fresh gate is open")
    func startsOpen() {
        let gate = SuspensionGate()
        #expect(!gate.isSuspended)
    }

    @Test("Suspensions nest and need matching resumes")
    func nestedSuspension() {
        let gate = SuspensionGate()
        gate.suspend()
        #expect(gate.isSuspended)
        gate.suspend()
        gate.resume()
        #expect(gate.isSuspended)
        gate.resume()
        #expect(!gate.isSuspended)
    }

    @Test("An unmatched resume does not make the gate negative")
    func resumeIsClamped() {
        let gate = SuspensionGate()
        gate.resume()
        #expect(!gate.isSuspended)
        gate.suspend()
        #expect(gate.isSuspended)
        gate.resume()
        #expect(!gate.isSuspended)
    }
}
