import SwiftUI
import NitsCore
import NitsPlatform

struct DisplaysSettingsView: View {
    @Environment(DisplayListModel.self) private var model
    @Environment(BrightnessManager.self) private var brightness

    var body: some View {
        Form {
            ResolutionStatusView()

            if model.displays.isEmpty {
                Section("Connected Displays") {
                    ContentUnavailableView(
                        "No Displays",
                        systemImage: "display.trianglebadge.exclamationmark",
                        description: Text("Connect a display to configure brightness, resolution, and HiDPI.")
                    )
                    .frame(maxWidth: .infinity)
                }
            } else {
                ForEach(model.displays) { display in
                    Section {
                        DisplayDetailView(display: display, brightness: brightness)
                        DisplayMemoryControls(manager: model.memory, display: display)
                    } header: {
                        Text(display.name)
                    }
                }
            }

            RememberArrangementControl(manager: model.memory)

            if model.builtInDisplay.isSupported {
                BuiltInDisplayControls(controller: model.builtInDisplay)
            }

            if let error = model.memory.lastError {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                        .textSelection(.enabled)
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
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                if display.isMain {
                    BadgeView(text: "Main")
                }
                if display.identity.isBuiltin {
                    BadgeView(text: "Built-in")
                }
                Spacer()
                modeSummary
            }

            ResolutionControls(display: display)

            BrightnessControlView(manager: brightness, displayID: display.displayID)

            LabeledContent("Identity") {
                Text(display.identity.persistenceKey)
                    .font(.caption.monospaced())
                    .foregroundStyle(.tertiary)
                    .textSelection(.enabled)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            LabeledContent("Hardware") {
                Text(verbatim: "Vendor \(display.identity.vendor) · Model \(display.identity.model) · \(display.modes.count) modes")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var modeSummary: some View {
        if let mode = display.currentMode {
            HStack(spacing: 4) {
                Text(mode.resolutionLabel)
                if let refresh = mode.refreshLabel {
                    Text("·")
                        .foregroundStyle(.secondary)
                    Text(refresh)
                }
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        } else {
            Label("No current mode", systemImage: "exclamationmark.triangle")
                .font(.caption)
                .foregroundStyle(.orange)
        }
    }
}
