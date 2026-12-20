import Foundation

/// A balanced, thread-safe on/off gate.
///
/// Work that must not overlap another UI-triggered hardware operation (for
/// example DDC/I2C traffic during a display transaction) checks `isSuspended`
/// before starting. Suspensions nest: every `suspend()` needs one `resume()`.
/// An unmatched `resume()` is ignored so a bookkeeping slip cannot leave the
/// gate stuck open.
public final class SuspensionGate: @unchecked Sendable {
    private let lock = NSLock()
    private var depth = 0

    public init() {}

    public var isSuspended: Bool {
        lock.lock()
        defer { lock.unlock() }
        return depth > 0
    }

    public func suspend() {
        lock.lock()
        depth += 1
        lock.unlock()
    }

    public func resume() {
        lock.lock()
        if depth > 0 {
            depth -= 1
        }
        lock.unlock()
    }
}
