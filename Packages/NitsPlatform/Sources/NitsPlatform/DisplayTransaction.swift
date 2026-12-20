import CoreGraphics
import Foundation
import NitsCore

public struct DisplayModeChange: Sendable {
    public let displayID: CGDirectDisplayID
    public let mode: ModeDescriptor?
    public let origin: DisplayOrigin?

    public init(
        displayID: CGDirectDisplayID,
        mode: ModeDescriptor? = nil,
        origin: DisplayOrigin? = nil
    ) {
        self.displayID = displayID
        self.mode = mode
        self.origin = origin
    }
}

public enum DisplayTransactionError: Error, Sendable, Equatable, LocalizedError {
    case beginFailed(Int32)
    case changeFailed(Int32)
    case commitFailed(Int32)
    case noMatchingMode(displayID: CGDirectDisplayID)
    case timedOut

    public var errorDescription: String? {
        switch self {
        case .beginFailed(let code):
            return "Display configuration could not start (CGError \(code))."
        case .changeFailed(let code):
            return "Display change failed (CGError \(code))."
        case .commitFailed(let code):
            return "Display configuration could not be committed (CGError \(code))."
        case .noMatchingMode(let displayID):
            return "No matching mode is available for display \(displayID)."
        case .timedOut:
            return "Display configuration timed out."
        }
    }
}

/// One WindowServer transaction for mode and origin changes.
///
/// All changes go through a single `CGBeginDisplayConfiguration` /
/// `CGCompleteDisplayConfiguration` pair so the desk does not flicker through
/// intermediate layouts. The blocking call is bounded by a timeout: CoreGraphics
/// reports only what was asked, never what took, so a timeout is not proof the
/// change did not land.
public enum DisplayTransaction {
    public static let defaultTimeout: TimeInterval = 10

    /// Auto-restores use `.forSession`; explicit user toggles use `.permanently`.
    public static func apply(
        _ changes: [DisplayModeChange],
        scope: CGConfigureOption,
        timeout: TimeInterval = defaultTimeout
    ) async -> Result<Void, DisplayTransactionError> {
        await run(seconds: timeout, fallback: .failure(.timedOut)) {
            perform(scope: scope) { config in
                applyChanges(changes, to: config)
            }
        }
    }

    /// Runs `apply` inside a Begin/Complete pair. `apply` returns nil on success or
    /// a `CGError` raw value on failure; the transaction is cancelled on failure.
    public static func perform(
        scope: CGConfigureOption,
        apply: (CGDisplayConfigRef) -> Int32?
    ) -> Result<Void, DisplayTransactionError> {
        var config: CGDisplayConfigRef?
        let begin = CGBeginDisplayConfiguration(&config)
        guard begin == .success, let config else {
            return .failure(.beginFailed(begin.rawValue))
        }
        if let error = apply(config) {
            CGCancelDisplayConfiguration(config)
            return .failure(.changeFailed(error))
        }
        let complete = CGCompleteDisplayConfiguration(config, scope)
        guard complete == .success else {
            CGCancelDisplayConfiguration(config)
            return .failure(.commitFailed(complete.rawValue))
        }
        return .success(())
    }

    /// Timeout wrapper around blocking WindowServer IPC. Only stops waiting: the
    /// underlying call can still land later. Pattern adapted from Crisp
    /// (MIT, https://github.com/didriksg/Crisp), `CGHelpers.runWithTimeout`.
    public static func run<T: Sendable>(
        seconds: TimeInterval,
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
            DispatchQueue.global().asyncAfter(deadline: .now() + seconds) {
                if once.claim() {
                    continuation.resume(returning: fallback)
                }
            }
        }
    }

    private static func applyChanges(
        _ changes: [DisplayModeChange],
        to config: CGDisplayConfigRef
    ) -> Int32? {
        var applied = 0
        for change in changes {
            guard let descriptor = change.mode else { continue }
            let targetID = mirrorSource(for: change.displayID) ?? change.displayID
            let result: CGError
            if let mode = DisplayModeCatalog.bestCGMode(for: descriptor, displayID: targetID) {
                result = CGConfigureDisplayWithDisplayMode(config, targetID, mode, nil)
            } else if let mode = DisplayModeCatalog.cgsMode(for: descriptor, displayID: targetID) {
                // Hidden HiDPI modes have no CGDisplayMode; apply the WindowServer
                // mode number inside the same transaction.
                result = SkyLightAPI.configureMode(
                    displayID: targetID,
                    modeNumber: mode.modeNumber,
                    config: config
                ) ?? .failure
            } else {
                continue
            }
            guard result == .success else { return result.rawValue }
            applied += 1
        }
        if applied == 0, changes.contains(where: { $0.mode != nil }) {
            return Int32(CGError.failure.rawValue)
        }

        for change in changes {
            guard let origin = change.origin else { continue }
            let displayID = change.displayID
            // A mirror target's origin is driven by its source; configuring it fails.
            guard CGDisplayIsInMirrorSet(displayID) == 0 else { continue }
            let result = CGConfigureDisplayOrigin(
                config,
                displayID,
                Int32(origin.x),
                Int32(origin.y)
            )
            guard result == .success else { return result.rawValue }
            applied += 1
        }
        if applied == 0, !changes.isEmpty {
            return Int32(CGError.failure.rawValue)
        }
        return nil
    }

    private static func mirrorSource(for displayID: CGDirectDisplayID) -> CGDirectDisplayID? {
        let source = CGDisplayMirrorsDisplay(displayID)
        guard source != kCGNullDirectDisplay else { return nil }
        return source
    }
}
