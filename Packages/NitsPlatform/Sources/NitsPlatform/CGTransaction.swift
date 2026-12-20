import CoreGraphics
import Foundation

/// A CoreGraphics display-configuration transaction with a bounded wait.
enum CGTransaction {
    enum Outcome: Sendable, Equatable {
        case success
        case beginFailed
        case changeFailed(Int32)
        case commitFailed(Int32)
        case timedOut
    }

    static func run(
        scope: CGConfigureOption,
        timeout: TimeInterval = 10,
        changes: @escaping @Sendable (CGDisplayConfigRef) -> CGError
    ) async -> Outcome {
        await BlockingCall.run(timeout: timeout, fallback: .timedOut) {
            var configuration: CGDisplayConfigRef?
            guard CGBeginDisplayConfiguration(&configuration) == .success,
                  let configuration
            else {
                return .beginFailed
            }

            let changed = changes(configuration)
            guard changed == .success else {
                CGCancelDisplayConfiguration(configuration)
                return .changeFailed(changed.rawValue)
            }

            let completed = CGCompleteDisplayConfiguration(configuration, scope)
            guard completed == .success else {
                CGCancelDisplayConfiguration(configuration)
                return .commitFailed(completed.rawValue)
            }
            return .success
        }
    }
}
