import AppKit
import NitsPlatform
import SwiftUI

@MainActor
final class MenuBarPanel: NSPanel {
    static let panelSize = NSSize(width: 380, height: 600)

    var onDismiss: (() -> Void)?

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
            rootView: MenuBarPanelView(
                model: model,
                brightness: brightness,
                closePanel: { [weak self] in self?.dismissPanel() }
            )
        )
        setContentSize(Self.panelSize)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        dismissPanel()
    }

    func dismissPanel() {
        orderOut(nil)
        onDismiss?()
    }

    /// Places the panel under the status item, kept inside the screen's visible
    /// frame so it never hangs off an edge on small or multi-display setups.
    func positionBelow(buttonRect: NSRect, screen: NSScreen?) {
        let size = Self.panelSize
        let visible = (screen ?? NSScreen.main)?.visibleFrame ?? buttonRect
        let margin: CGFloat = 8
        let maxX = visible.maxX - size.width - margin
        let x = min(max(buttonRect.midX - size.width / 2, visible.minX + margin), maxX)
        let y = max(buttonRect.minY - size.height - 6, visible.minY + margin)
        setFrame(NSRect(x: x, y: y, width: size.width, height: size.height), display: true)
    }
}
