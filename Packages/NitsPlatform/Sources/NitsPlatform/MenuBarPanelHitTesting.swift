import CoreGraphics

/// Decides whether a mouse-down outside Nits should dismiss the menu-bar panel.
///
/// Clicks on the status item belong to the app: the button action toggles the
/// panel, so dismissing on the same click would fight that toggle. Clicks
/// inside the panel are interaction, not dismissal.
public enum MenuBarPanelHitTesting {
    public static func shouldDismiss(
        clickAt location: CGPoint,
        panelFrame: CGRect,
        statusItemFrame: CGRect
    ) -> Bool {
        !panelFrame.contains(location) && !statusItemFrame.contains(location)
    }
}
