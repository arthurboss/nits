/// Decides which app windows the launch cleanup may close.
///
/// The status bar owns a private `NSStatusBarWindow`; closing it blanks the
/// menu bar item and makes it unclickable, so it must always be kept.
public enum AppWindowDismissal {
    static let statusBarWindowClassName = "NSStatusBarWindow"

    public static func shouldDismiss(
        isVisible: Bool,
        isMenuBarPanel: Bool,
        className: String
    ) -> Bool {
        isVisible && !isMenuBarPanel && className != statusBarWindowClassName
    }
}
