import CoreGraphics

/// Places the menu-bar panel under the status item while keeping it on screen.
public enum MenuBarPanelPlacement {
    public static func frame(
        buttonRect: CGRect,
        visibleFrame: CGRect,
        panelSize: CGSize,
        margin: CGFloat = 8,
        gap: CGFloat = 6
    ) -> CGRect {
        let minX = visibleFrame.minX + margin
        let maxX = visibleFrame.maxX - panelSize.width - margin
        let preferredX = buttonRect.midX - panelSize.width / 2
        let x = min(max(preferredX, minX), max(minX, maxX))

        let minY = visibleFrame.minY + margin
        let preferredY = buttonRect.minY - panelSize.height - gap
        let y: CGFloat
        if panelSize.height + 2 * margin <= visibleFrame.height {
            y = max(preferredY, minY)
        } else {
            // The panel is taller than the usable screen: align its top edge
            // with the visible area instead of letting it overflow upward.
            y = visibleFrame.maxY - panelSize.height - margin
        }

        return CGRect(x: x, y: y, width: panelSize.width, height: panelSize.height)
    }
}
