import AppKit
import NitsPlatform
import SwiftUI

@MainActor
final class MenuBarPanel: NSPanel {
    static let panelSize = NSSize(width: 340, height: 560)

    init(model: DisplayListModel, brightness: BrightnessManager) {
        super.init(
            contentRect: NSRect(origin: .zero, size: Self.panelSize),
            styleMask: [.nonactivatingPanel, .titled, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        isFloatingPanel = true
        level = .statusBar
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isMovableByWindowBackground = false
        hidesOnDeactivate = false
        animationBehavior = .utilityWindow
        collectionBehavior = [.auxiliary, .moveToActiveSpace, .fullScreenAuxiliary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true

        contentViewController = NSHostingController(
            rootView: MenuBarPanelView(model: model, brightness: brightness)
        )
        setContentSize(Self.panelSize)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    func positionBelow(buttonRect: NSRect) {
        let size = Self.panelSize
        let x = buttonRect.midX - size.width / 2
        let y = buttonRect.minY - size.height - 6
        setFrame(NSRect(x: x, y: y, width: size.width, height: size.height), display: true)
    }
}
