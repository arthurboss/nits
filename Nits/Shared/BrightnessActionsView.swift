import SwiftUI
import NitsPlatform

/// Software blackout and DDC panel power actions for one display.
struct BrightnessActionsView: View {
    var manager: BrightnessManager
    let displayID: CGDirectDisplayID

    var body: some View {
        if let state = manager.state(for: displayID) {
            let canBlackout = manager.canBlackout(for: displayID)
            HStack(spacing: 8) {
                Button {
                    manager.blackout(for: displayID)
                } label: {
                    Label("Blackout", systemImage: "moon.fill")
                }
                .help(blackoutHelp(for: state, canBlackout: canBlackout))
                .disabled(!canBlackout)

                if state.supportsPanelOff {
                    Button {
                        Task { await manager.setPanelOff(!state.isPanelOff, for: displayID) }
                    } label: {
                        Label(
                            state.isPanelOff ? "Panel On" : "Panel Off",
                            systemImage: "power"
                        )
                    }
                    .help("Ask the monitor to switch its panel off over DDC")
                }

                Spacer(minLength: 0)
            }
            .controlSize(.regular)
            .buttonStyle(.bordered)
        }
    }

    private func blackoutHelp(for state: DisplayBrightnessState, canBlackout: Bool) -> String {
        if !state.canAdjust {
            return String(localized: "Brightness is unavailable for this display")
        }
        if !canBlackout {
            return String(localized: "Keep another display visible to black out this one")
        }
        return String(localized: "Software blackout: the backlight stays on")
    }
}

/// Explains which brightness route is driving the panel, plus any warning or status.
struct BrightnessRouteNoteView: View {
    let state: DisplayBrightnessState

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let warning = state.warning {
                Label(warning, systemImage: "exclamationmark.triangle")
                    .font(.caption2)
                    .foregroundStyle(.orange)
            }
            if let status = state.statusMessage {
                Label(status, systemImage: "exclamationmark.circle")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                Text(routeDescription(state))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private func routeDescription(_ state: DisplayBrightnessState) -> String {
        switch state.route {
        case .displayServices:
            return String(localized: "Native panel brightness over DisplayServices.")
        case .ddc:
            return String(localized: "Hardware brightness over DDC/CI. Blackout only dims the image.")
        case .gamma:
            return String(localized: "Software dimming only. At 0 the image is black, the backlight stays on.")
        case .overlay:
            return String(localized: "Dimming overlay: this display ignores gamma tables.")
        case .unsupported:
            return String(localized: "No brightness route is available for this display.")
        }
    }
}
