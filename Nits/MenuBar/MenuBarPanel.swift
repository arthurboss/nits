import AppKit
import NitsPlatform
import SwiftUI

@MainActor
final class MenuBarPanel: NSPanel {
    static let panelWidth: CGFloat = 380
    static let maxContentHeight: CGFloat = 460
    private static let fallbackSize = NSSize(width: panelWidth, height: 240)

    var onDismiss: (() -> Void)?

    private let hosting: NSHostingView<MenuBarPanelView>
    private var anchor: (buttonRect: NSRect, screen: NSScreen?)?
    private var measuredHeight: CGFloat = fallbackSize.height

    init(
        model: DisplayListModel,
        brightness: BrightnessManager,
        brightnessKeys: BrightnessKeyMonitor,
        sleepPrevention: DisplaySleepPrevention
    ) {
        hosting = NSHostingView(
            rootView: MenuBarPanelView(
                model: model,
                brightness: brightness,
                brightnessKeys: brightnessKeys,
                sleepPrevention: sleepPrevention,
                maxContentHeight: Self.maxContentHeight
            )
        )
        super.init(
            contentRect: NSRect(origin: .zero, size: Self.fallbackSize),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )

        isFloatingPanel = true
        level = .statusBar
        isMovableByWindowBackground = false
        hidesOnDeactivate = false
        animationBehavior = .utilityWindow
        collectionBehavior = [.auxiliary, .moveToActiveSpace, .fullScreenAuxiliary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true

        hosting.translatesAutoresizingMaskIntoConstraints = true
        hosting.autoresizingMask = [.width, .height]
        hosting.frame = NSRect(origin: .zero, size: Self.fallbackSize)
        hosting.rootView = MenuBarPanelView(
            model: model,
            brightness: brightness,
            brightnessKeys: brightnessKeys,
            sleepPrevention: sleepPrevention,
            maxContentHeight: Self.maxContentHeight,
            closePanel: { [weak self] in self?.dismissPanel() },
            onHeightChange: { [weak self] height in
                Task { @MainActor [weak self] in
                    self?.contentHeightDidChange(height)
                }
            }
        )
        contentView = hosting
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
    /// The remembered anchor lets the panel grow and shrink in place when its
    /// content changes height.
    func positionBelow(buttonRect: NSRect, screen: NSScreen?) {
        let anchor = (buttonRect: buttonRect, screen: screen)
        self.anchor = anchor
        applyFrame(panelSize: currentSize(), anchor: anchor, animated: false)
    }

    private func contentHeightDidChange(_ height: CGFloat) {
        guard height.isFinite, height > 0 else { return }
        let rounded = ceil(height)
        guard abs(rounded - measuredHeight) >= 1 else { return }
        measuredHeight = rounded
        let panelSize = NSSize(width: Self.panelWidth, height: rounded)
        if let anchor {
            applyFrame(panelSize: panelSize, anchor: anchor, animated: isVisible)
        } else {
            setContentSize(panelSize)
        }
    }

    private func currentSize() -> NSSize {
        NSSize(width: Self.panelWidth, height: measuredHeight)
    }

    private func applyFrame(
        panelSize: NSSize,
        anchor: (buttonRect: NSRect, screen: NSScreen?),
        animated: Bool
    ) {
        let visible = (anchor.screen ?? NSScreen.main)?.visibleFrame ?? anchor.buttonRect
        let frame = MenuBarPanelPlacement.frame(
            buttonRect: anchor.buttonRect,
            visibleFrame: visible,
            panelSize: panelSize
        )
        setFrame(frame, display: true, animate: animated)
    }
}
