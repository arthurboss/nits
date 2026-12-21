import CoreGraphics
import Testing
@testable import NitsPlatform

@Suite("Menu bar panel placement")
struct MenuBarPanelPlacementTests {
    private let screen = CGRect(x: 0, y: 0, width: 1728, height: 1084)
    private let size = CGSize(width: 380, height: 600)

    @Test("Panel is centred under the status item and below the menu bar")
    func centeredUnderStatusItem() {
        let frame = MenuBarPanelPlacement.frame(
            buttonRect: CGRect(x: 986, y: 1086.5, width: 22.5, height: 29),
            visibleFrame: screen,
            panelSize: size
        )
        #expect(frame.origin.x == 807.25)
        #expect(frame.origin.y == 480.5)
        #expect(frame.size == size)
    }

    @Test("Panel stays inside the right edge")
    func rightEdge() {
        let frame = MenuBarPanelPlacement.frame(
            buttonRect: CGRect(x: 1700, y: 1086.5, width: 24, height: 29),
            visibleFrame: screen,
            panelSize: size
        )
        #expect(frame.origin.x == screen.maxX - size.width - 8)
    }

    @Test("Panel stays inside the left edge")
    func leftEdge() {
        let frame = MenuBarPanelPlacement.frame(
            buttonRect: CGRect(x: 0, y: 1086.5, width: 24, height: 29),
            visibleFrame: screen,
            panelSize: size
        )
        #expect(frame.origin.x == 8)
    }

    @Test("Panel does not drop below the visible frame")
    func bottomEdge() {
        let frame = MenuBarPanelPlacement.frame(
            buttonRect: CGRect(x: 800, y: 100, width: 24, height: 29),
            visibleFrame: screen,
            panelSize: size
        )
        #expect(frame.origin.y == 8)
    }

    @Test("Narrow screen keeps the panel's left edge visible")
    func narrowScreen() {
        let narrow = CGRect(x: 0, y: 0, width: 300, height: 1084)
        let frame = MenuBarPanelPlacement.frame(
            buttonRect: CGRect(x: 200, y: 1086.5, width: 24, height: 29),
            visibleFrame: narrow,
            panelSize: size
        )
        #expect(frame.origin.x == 8)
    }

    @Test("Short screen aligns the panel top with the visible area")
    func shortScreen() {
        let short = CGRect(x: 0, y: 0, width: 1728, height: 500)
        let frame = MenuBarPanelPlacement.frame(
            buttonRect: CGRect(x: 800, y: 502, width: 24, height: 29),
            visibleFrame: short,
            panelSize: size
        )
        #expect(frame.origin.y == short.maxY - size.height - 8)
    }
}
