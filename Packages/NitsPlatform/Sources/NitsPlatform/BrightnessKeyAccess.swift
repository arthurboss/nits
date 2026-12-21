import AppKit
@preconcurrency import ApplicationServices
import Foundation

/// Accessibility (TCC) access used by the brightness-key event tap.
///
/// A session event tap needs the process to be trusted for Accessibility. Nits
/// cannot grant this itself: the user turns it on in System Settings. The
/// helpers here only check trust and take the user there.
@MainActor
public enum BrightnessKeyAccess {
    private static let trustPromptKey =
        kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String

    public static var isTrusted: Bool {
        AXIsProcessTrusted()
    }

    /// Shows the system Accessibility prompt. Returns the current trust state;
    /// it is false until the user flips the switch.
    @discardableResult
    public static func requestTrustPrompt() -> Bool {
        let options = [trustPromptKey: true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    /// Opens System Settings > Privacy & Security > Accessibility.
    public static func openAccessibilitySettings() {
        guard let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        ) else { return }
        NSWorkspace.shared.open(url)
    }
}
