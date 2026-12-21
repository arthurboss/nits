import SwiftUI
import NitsCore
import NitsPlatform

struct DisplayMemoryControls: View {
    var manager: DisplayMemoryManager
    let display: ConnectedDisplay

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(
                "Remember this display's mode",
                isOn: Binding(
                    get: { manager.isRemembering(display.identity) },
                    set: { manager.setRemembering($0, for: display.identity) }
                )
            )
            .help("Reapply the current resolution, refresh rate, and HiDPI choice when this display reconnects.")

            Text("Reapplies the saved resolution, refresh rate, and HiDPI choice when this display reconnects.")
                .font(.caption)
                .foregroundStyle(.secondary)

            if manager.ambiguousKeys.contains(display.identity.persistenceKey) {
                Label(
                    "Another attached display has the same identity. Saved modes are not applied automatically to avoid guessing.",
                    systemImage: "exclamationmark.triangle"
                )
                .font(.caption)
                .foregroundStyle(.orange)
            } else if let saved = manager.savedMode(for: display.identity) {
                savedModeLabel(saved)
            } else {
                Text("No saved mode yet.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private func savedModeLabel(_ saved: SavedDisplayMode) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "bookmark.fill")
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            if let refresh = saved.refreshLabel {
                Text("Saved: \(saved.resolutionLabel) · \(refresh)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("Saved: \(saved.resolutionLabel)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct RememberArrangementControl: View {
    var manager: DisplayMemoryManager

    var body: some View {
        Section("Display Memory") {
            Toggle(
                "Remember display arrangement",
                isOn: Binding(
                    get: { manager.rememberArrangement },
                    set: { manager.setRememberArrangement($0) }
                )
            )
            .help("Restore each display's position when the same set of displays reconnects.")

            Text("Restores each display's position when the same set of displays reconnects.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
