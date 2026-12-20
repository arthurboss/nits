import Foundation

/// Runs a blocking WindowServer/IPC call off the main thread with a timeout.
/// The timeout only stops waiting: CoreGraphics transactions cannot be
/// cancelled, so a timed-out commit may still land later.
enum BlockingCall {
    static func run<T: Sendable>(
        timeout: TimeInterval,
        fallback: T,
        operation: @escaping @Sendable () -> T
    ) async -> T {
        await withCheckedContinuation { continuation in
            let once = ResumeOnce()
            DispatchQueue.global(qos: .userInitiated).async {
                let result = operation()
                if once.claim() {
                    continuation.resume(returning: result)
                }
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) {
                if once.claim() {
                    continuation.resume(returning: fallback)
                }
            }
        }
    }
}

/// Hands the continuation to whichever closure gets there first.
private final class ResumeOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var resumed = false

    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !resumed else { return false }
        resumed = true
        return true
    }
}
