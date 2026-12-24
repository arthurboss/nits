/// Gate for acting on a display reconfiguration burst.
///
/// The monitor normally waits until CoreGraphics reports an active display with a
/// mode, because a panel can be listed before its mode list is populated. One state
/// must not be waited out: the built-in display is off and the external that
/// justified turning it off is unplugged. macOS then reports no active display at
/// all, and that is exactly the state Nits has to undo.
public enum DisplayConfigurationReadiness {
    public static func shouldReact(
        activeDisplaysWithModes: Int,
        builtIn: DisplayPresence?
    ) -> Bool {
        if activeDisplaysWithModes > 0 { return true }
        guard let builtIn, builtIn.kind == .builtIn else { return false }
        return !builtIn.isOnline
    }
}
