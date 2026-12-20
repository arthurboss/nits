import CoreGraphics
import Foundation
import NitsCore

// CGDisplayMode is an immutable CoreGraphics object. The apply path hands it to
// a background queue; the transaction owns it for the duration of the call.
extension CGDisplayMode: @unchecked @retroactive Sendable {}

public enum DisplayModeApplyError: LocalizedError, Equatable, Sendable {
    case displayUnavailable(CGDirectDisplayID)
    case modeUnavailable
    case hiddenModeUnavailable
    case configurationFailed(Int32)
    case timedOut

    public var errorDescription: String? {
        switch self {
        case .displayUnavailable:
            return "The display is no longer connected."
        case .modeUnavailable:
            return "That display mode is not available."
        case .hiddenModeUnavailable:
            return "The hidden display-mode API is unavailable on this macOS version."
        case .configurationFailed(let code):
            return "macOS rejected the display mode change (error \(code))."
        case .timedOut:
            return "macOS did not finish the display mode change in time. It may still apply."
        }
    }
}

/// Applies a mode with the public CoreGraphics transaction, falling back to
/// the private CGS mode table for modes CoreGraphics hides.
public enum DisplayModeApplier {
    @MainActor
    public static func apply(
        _ mode: ModeDescriptor,
        to displayID: CGDirectDisplayID,
        scope: CGConfigureOption = .permanently
    ) async -> Result<Void, DisplayModeApplyError> {
        guard DisplayAPI.onlineDisplayIDs().contains(displayID) else {
            return .failure(.displayUnavailable(displayID))
        }

        if let cgMode = DisplayAPI.cgMode(for: displayID, matching: mode) {
            let outcome = await CGTransaction.run(scope: scope) { configuration in
                CGConfigureDisplayWithDisplayMode(configuration, displayID, cgMode, nil)
            }
            switch outcome {
            case .success:
                return .success(())
            case .timedOut:
                return .failure(.timedOut)
            case .beginFailed, .changeFailed, .commitFailed:
                break // A CGS-hidden mode has no CGDisplayMode; try the private table.
            }
        }

        guard SkyLightAPI.isAvailable else {
            return .failure(.hiddenModeUnavailable)
        }
        let outcome = await CGTransaction.run(scope: scope) { configuration in
            SkyLightAPI.configureMode(
                displayID: displayID,
                modeNumber: mode.ioDisplayModeID,
                config: configuration
            ) ?? CGError.failure
        }
        switch outcome {
        case .success:
            return .success(())
        case .timedOut:
            return .failure(.timedOut)
        case .beginFailed:
            return .failure(.configurationFailed(CGError.failure.rawValue))
        case .changeFailed(let code), .commitFailed(let code):
            return .failure(.configurationFailed(code))
        }
    }
}
