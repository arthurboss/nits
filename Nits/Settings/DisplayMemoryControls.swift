import SwiftUI
import NitsCore
import NitsPlatform

struct DisplayMemoryControls: View {
    var manager: DisplayMemoryManager
    let display: ConnectedDisplay

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle(
                "Remember this display's mode",
                isOn: Binding(
                    get: { manager.isRemembering(display.identity) },
                    set: { manager.setRemembering($0, for: display.identity) }
                )
            )

            if manager.ambiguousKeys.contains(display.identity.persistenceKey) {
                Label(
                    "Another attached display has the same identity. Saved modes are not applied automatically to avoid guessing.",
                    systemImage: "exclamationmark.triangle"
                )
                .font(.caption)
                .foregroundStyle(.orange)
            } else if let saved = manager.savedMode(for: display.identity) {
                Text(savedModeDescription(saved))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("No saved mode yet.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 2)
    }

    private func savedModeDescription(_ saved: SavedDisplayMode) -> String {
        let refresh = saved.refreshLabel.map { " · \($0)" } ?? ""
        return "Saved: \(saved.resolutionLabel)\(refresh)"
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
            Text("Restores each display's position when the same set of displays reconnects.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
