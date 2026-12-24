/// Gate for acting on a display reconfiguration burst.
///
/// The monitor normally waits until CoreGraphics reports an active display with a
/// mode, because a panel can be listed before its mode list is populated. One state
/// must not be waited out: the built-in display is off and the external that
/// justified turning it off is unplugged. macOS then reports no active display at
/// all, and that is exactly the state Nits has to undo.
public enum DisplayConfigurationReadiness {
    /// `builtInParked` comes from the controller's own memory, so the gate still
    /// reacts when the WindowServer omits a SkyLight-disabled built-in from every
    /// display list and `builtIn` is therefore nil.
    public static func shouldReact(
        activeDisplaysWithModes: Int,
        builtIn: DisplayPresence?,
        builtInParked: Bool = false
    ) -> Bool {
        if activeDisplaysWithModes > 0 { return true }
        if builtInParked { return true }
        guard let builtIn, builtIn.kind == .builtIn else { return false }
        return !builtIn.isOnline
    }
}
