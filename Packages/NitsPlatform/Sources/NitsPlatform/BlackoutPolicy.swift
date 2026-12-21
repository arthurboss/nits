import CoreGraphics

/// Decides when a software blackout is safe: the display must support
/// brightness control and at least one other active display must still show
/// an image, so the user is never left with every screen black.
public enum BlackoutPolicy {
    public static func allowsBlackout(
        for displayID: CGDirectDisplayID,
        states: [DisplayBrightnessState]
    ) -> Bool {
        guard let state = states.first(where: { $0.displayID == displayID }),
              state.canAdjust
        else { return false }
        return states.contains { $0.displayID != displayID && !$0.isBlackout }
    }
}
