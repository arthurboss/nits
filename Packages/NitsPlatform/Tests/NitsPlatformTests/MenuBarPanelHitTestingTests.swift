import CoreGraphics
import Testing
@testable import NitsPlatform

@Suite("Menu bar panel hit testing")
struct MenuBarPanelHitTestingTests {
    private let panel = CGRect(x: 800, y: 400, width: 380, height: 600)
    private let statusItem = CGRect(x: 986, y: 1086, width: 24, height: 29)

    @Test("Clicks inside the panel dismiss nothing")
    func clickInsidePanel() {
        #expect(!MenuBarPanelHitTesting.shouldDismiss(
            clickAt: CGPoint(x: 990, y: 700),
            panelFrame: panel,
            statusItemFrame: statusItem
        ))
    }

    @Test("Clicks on the status item dismiss nothing")
    func clickOnStatusItem() {
        #expect(!MenuBarPanelHitTesting.shouldDismiss(
            clickAt: CGPoint(x: 998, y: 1100),
            panelFrame: panel,
            statusItemFrame: statusItem
        ))
    }

    @Test("Clicks elsewhere dismiss the panel")
    func clickOutside() {
        #expect(MenuBarPanelHitTesting.shouldDismiss(
            clickAt: CGPoint(x: 300, y: 300),
            panelFrame: panel,
            statusItemFrame: statusItem
        ))
        #expect(MenuBarPanelHitTesting.shouldDismiss(
            clickAt: CGPoint(x: 1200, y: 1100),
            panelFrame: panel,
            statusItemFrame: statusItem
        ))
    }

    @Test("Edges of the panel and status item count as inside")
    func edgesCountAsInside() {
        #expect(!MenuBarPanelHitTesting.shouldDismiss(
            clickAt: CGPoint(x: panel.minX, y: panel.minY),
            panelFrame: panel,
            statusItemFrame: statusItem
        ))
        #expect(!MenuBarPanelHitTesting.shouldDismiss(
            clickAt: CGPoint(x: statusItem.minX, y: statusItem.minY),
            panelFrame: panel,
            statusItemFrame: statusItem
        ))
    }

    @Test("A missing status item frame only protects panel clicks")
    func missingStatusItemFrame() {
        #expect(!MenuBarPanelHitTesting.shouldDismiss(
            clickAt: CGPoint(x: 990, y: 700),
            panelFrame: panel,
            statusItemFrame: .null
        ))
        #expect(MenuBarPanelHitTesting.shouldDismiss(
            clickAt: CGPoint(x: 998, y: 1100),
            panelFrame: panel,
            statusItemFrame: .null
        ))
    }
}
