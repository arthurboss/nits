import Foundation
import NitsCore
import NitsPlatform
import SwiftUI

/// Per-display brightness control shared by the menu-bar panel and Settings.
/// The slider is one combined 0...100 value; the footer explains which route
/// is actually driving the panel so "black" is never oversold.
struct BrightnessControlView: View {
    var manager: BrightnessManager
    let displayID: CGDirectDisplayID
    var compact = false

    var body: some View {
        if let state = manager.state(for: displayID) {
            content(state)
        } else {
            Label("Brightness unavailable", systemImage: "sun.max.slash")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func content(_ state: DisplayBrightnessState) -> some View {
        let stack = VStack(alignment: .leading, spacing: compact ? 5 : 8) {
            header(state)
            slider(state)
            actions(state)
            routeNote(state)
        }
        if compact {
            stack
        } else {
            stack
                .padding(12)
                .rowSurface(cornerRadius: 10)
        }
    }

    private func header(_ state: DisplayBrightnessState) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Label("Brightness", systemImage: "sun.max")
                .font(compact ? .caption.weight(.medium) : .subheadline.weight(.medium))
            Spacer()
            Text("\(state.percentage)%")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .contentTransition(.numericText())
                .animation(.snappy(duration: 0.15), value: state.percentage)
                .accessibilityLabel("Brightness \(state.percentage) percent")
        }
    }

    private func slider(_ state: DisplayBrightnessState) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "sun.min")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Slider(value: combinedBinding(state), in: 0...1)
                .controlSize(compact ? .small : .regular)
                .disabled(!state.canAdjust)
                .accessibilityLabel("Brightness for \(state.name)")
                .accessibilityValue("\(state.percentage) percent")
                .help("Drag to dim. The bottom of the slider is black (the backlight stays on).")
            Image(systemName: "sun.max.fill")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
    }

    private func actions(_ state: DisplayBrightnessState) -> some View {
        HStack(spacing: 10) {
            Button {
                manager.blackout(for: displayID)
            } label: {
                Label("Blackout", systemImage: "moon.fill")
            }
            .help("Software blackout: the backlight stays on")
            .disabled(!state.canAdjust)

            if state.supportsPanelOff {
                Button {
                    Task { await manager.setPanelOff(!state.isPanelOff, for: displayID) }
                } label: {
                    if state.isPanelOff {
                        Label("Panel On", systemImage: "power")
                    } else {
                        Label("Panel Off", systemImage: "power")
                    }
                }
                .help("Ask the monitor to switch its panel off over DDC")
            }

            Spacer()
        }
        .font(.caption)
        .buttonStyle(.borderless)
        .controlSize(compact ? .small : .regular)
    }

    @ViewBuilder
    private func routeNote(_ state: DisplayBrightnessState) -> some View {
        if let warning = state.warning {
            Label(warning, systemImage: "exclamationmark.triangle")
                .font(.caption2)
                .foregroundStyle(.orange)
        }
        if let status = state.statusMessage {
            Label(status, systemImage: "exclamationmark.circle")
                .font(.caption2)
                .foregroundStyle(.secondary)
        } else if !compact || state.route == .gamma || state.route == .overlay {
            Text(routeDescription(state))
                .font(.caption2)
                .foregroundStyle(.tertiary)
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

    private func combinedBinding(_ state: DisplayBrightnessState) -> Binding<Double> {
        Binding(
            get: { manager.state(for: displayID)?.combined ?? state.combined },
            set: { manager.setCombined($0, for: displayID) }
        )
    }
}
