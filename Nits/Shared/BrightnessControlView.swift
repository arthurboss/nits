import SwiftUI
import NitsPlatform

/// Per-display brightness control for Settings, composed from the shared
/// slider row, action buttons and route note.
struct BrightnessControlView: View {
    var manager: BrightnessManager
    let displayID: CGDirectDisplayID

    var body: some View {
        if let state = manager.state(for: displayID) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Label("Brightness", systemImage: "sun.max")
                        .font(.subheadline.weight(.medium))
                    Spacer()
                    if state.isPanelOff {
                        BadgeView(text: "Panel off", style: .accent)
                    }
                }
                BrightnessSliderRow(
                    manager: manager,
                    displayID: displayID,
                    controlSize: .regular
                )
                BrightnessActionsView(manager: manager, displayID: displayID)
                BrightnessRouteNoteView(state: state)
            }
            .padding(12)
            .rowSurface(cornerRadius: 12)
        } else {
            Label("Brightness unavailable", systemImage: "sun.max.slash")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
