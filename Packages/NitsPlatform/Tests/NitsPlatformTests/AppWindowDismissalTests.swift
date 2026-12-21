import Testing
@testable import NitsPlatform

@Suite("App window dismissal")
struct AppWindowDismissalTests {
    @Test("Visible restored windows are dismissed")
    func visibleRestoredWindow() {
        #expect(AppWindowDismissal.shouldDismiss(
            isVisible: true,
            isMenuBarPanel: false,
            className: "NSWindow"
        ))
    }

    @Test("The status bar window is kept")
    func statusBarWindowKept() {
        #expect(!AppWindowDismissal.shouldDismiss(
            isVisible: true,
            isMenuBarPanel: false,
            className: "NSStatusBarWindow"
        ))
    }

    @Test("The menu bar panel is kept")
    func menuBarPanelKept() {
        #expect(!AppWindowDismissal.shouldDismiss(
            isVisible: true,
            isMenuBarPanel: true,
            className: "MenuBarPanel"
        ))
    }

    @Test("Hidden windows are left alone")
    func hiddenWindowKept() {
        #expect(!AppWindowDismissal.shouldDismiss(
            isVisible: false,
            isMenuBarPanel: false,
            className: "NSWindow"
        ))
    }
}
