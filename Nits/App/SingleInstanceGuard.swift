import AppKit
import Darwin

/// Enforces one Nits process per user.
///
/// The advisory `flock` is the source of truth: two launches that race at
/// startup serialize on the lock, so enumerating running applications cannot
/// miss a simultaneous competitor. A second instance that loses the lock
/// hands focus to the first and terminates before creating any UI.
@MainActor
final class SingleInstanceGuard {
    /// Another copy of the app discovered at startup, if any.
    private(set) var otherInstance: NSRunningApplication?

    private var lockDescriptor: Int32 = -1

    /// Returns true when this process owns the instance lock.
    func acquire() -> Bool {
        let path = lockFilePath()
        let descriptor = open(path, O_CREAT | O_RDWR | O_CLOEXEC, S_IRUSR | S_IWUSR)
        guard descriptor >= 0 else { return false }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            close(descriptor)
            return false
        }
        lockDescriptor = descriptor
        writeOwnerPID(to: descriptor)
        otherInstance = runningOtherInstance()
        return true
    }

    func release() {
        guard lockDescriptor >= 0 else { return }
        flock(lockDescriptor, LOCK_UN)
        close(lockDescriptor)
        lockDescriptor = -1
    }

    /// Brings the existing copy forward; harmless when no other copy exists.
    func activateOtherInstance() {
        if let otherInstance {
            _ = otherInstance.activate(options: [])
        } else {
            _ = runningOtherInstance()?.activate(options: [])
        }
    }

    private func lockFilePath() -> String {
        if let override = ProcessInfo.processInfo.environment["NITS_INSTANCE_LOCK_PATH"], !override.isEmpty {
            let url = URL(fileURLWithPath: override)
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            return url.path
        }
        let support = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Nits", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
            return support.appendingPathComponent("instance.lock").path
        } catch {
            // Keep the guarantee when Application Support is unavailable.
            return URL(fileURLWithPath: NSTemporaryDirectory())
                .appendingPathComponent("Nits-instance.lock").path
        }
    }

    private func runningOtherInstance() -> NSRunningApplication? {
        guard let bundleIdentifier = Bundle.main.bundleIdentifier else { return nil }
        return NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
            .first { $0.processIdentifier != getpid() }
    }

    private func writeOwnerPID(to descriptor: Int32) {
        let line = "\(getpid())\n"
        _ = ftruncate(descriptor, 0)
        _ = line.withCString { write(descriptor, $0, strlen($0)) }
    }
}
