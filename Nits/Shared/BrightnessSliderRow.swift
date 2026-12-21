import SwiftUI
import NitsCore
import NitsPlatform

/// Inline brightness slider shared by the menu-bar panel and Settings.
struct BrightnessSliderRow: View {
    var manager: BrightnessManager
    let displayID: CGDirectDisplayID
    var controlSize: ControlSize = .small
    var showsPercentage = true

    var body: some View {
        if let state = manager.state(for: displayID) {
            content(state)
        } else {
            Label("Brightness unavailable", systemImage: "sun.max.slash")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func content(_ state: DisplayBrightnessState) -> some View {
        HStack(spacing: 8) {
            Image(systemName: state.isBlackout ? "moon.fill" : "sun.max.fill")
                .font(.system(size: 11, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.secondary)
                .frame(width: 16)
                .accessibilityHidden(true)

            Slider(value: combinedBinding(state), in: 0...1, step: BrightnessCurve.combinedStep)
                .controlSize(controlSize)
                .disabled(!state.canAdjust)
                .accessibilityLabel("Brightness for \(state.name)")
                .accessibilityValue("\(state.percentage) percent")
                .help("Adjusts in 2% steps. The bottom of the slider is black (the backlight stays on).")

            if showsPercentage {
                Text("\(state.percentage)%")
                    .font(.caption.monospacedDigit().weight(.medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 38, alignment: .trailing)
                    .contentTransition(.numericText())
                    .animation(.snappy(duration: 0.15), value: state.percentage)
                    .accessibilityLabel("Brightness \(state.percentage) percent")
            }
        }
    }

    private func combinedBinding(_ state: DisplayBrightnessState) -> Binding<Double> {
        Binding(
            get: { manager.state(for: displayID)?.combined ?? state.combined },
            set: { manager.setCombined($0, for: displayID) }
        )
    }
}
