import SwiftUI
import NitsCore
import NitsPlatform

struct DisplaysSettingsView: View {
    @Environment(DisplayListModel.self) private var model
    @Environment(BrightnessManager.self) private var brightness

    var body: some View {
        Form {
            Section("Connected Displays") {
                if model.displays.isEmpty {
                    Text("No displays connected.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(model.displays) { display in
                        DisplayDetailView(display: display, brightness: brightness)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct DisplayDetailView: View {
    let display: ConnectedDisplay
    let brightness: BrightnessManager

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(display.name)
                    .font(.headline)
                if display.isMain {
                    Text("Main")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Text(display.currentMode?.resolutionLabel ?? "Unknown mode")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Text(display.identity.persistenceKey)
                .font(.caption.monospaced())
                .foregroundStyle(.tertiary)
                .textSelection(.enabled)

            Text(verbatim: "Vendor \(display.identity.vendor) · Model \(display.identity.model) · \(display.modes.count) modes")
                .font(.caption)
                .foregroundStyle(.tertiary)

            BrightnessControlView(manager: brightness, displayID: display.displayID)
        }
        .padding(.vertical, 4)
    }
}
