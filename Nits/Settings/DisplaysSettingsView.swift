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
                Section {
                    ContentUnavailableView {
                        Label("No Displays", systemImage: "display.trianglebadge.exclamationmark")
                    } description: {
                        Text("Connect a display to configure brightness, resolution, and HiDPI.")
                    } actions: {
                        Button("Refresh") {
                            model.refresh()
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            } else {
                ForEach(model.displays) { display in
                    Section {
                        DisplayDetailView(display: display, brightness: brightness)
                        DisplayMemoryControls(manager: model.memory, display: display)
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
        VStack(alignment: .leading, spacing: 14) {
            header

            ResolutionControls(display: display)

            BrightnessControlView(manager: brightness, displayID: display.displayID)

            DisclosureGroup {
                VStack(alignment: .leading, spacing: 8) {
                    infoRow(label: "Identity", value: display.identity.persistenceKey, monospaced: true)
                    infoRow(
                        label: "Hardware",
                        value: "Vendor \(display.identity.vendor) · Model \(display.identity.model) · \(display.modes.count) modes",
                        monospaced: false
                    )
                }
                .padding(.top, 8)
            } label: {
                Label("Display details", systemImage: "info.circle")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private var header: some View {
        HStack(spacing: 12) {
            IconTile(systemImage: display.identity.isBuiltin ? "laptopcomputer" : "display", size: 40)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(display.name)
                        .font(.title3.weight(.semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if display.isMain {
                        BadgeView(text: "Main", style: .accent)
                    }
                    if display.identity.isBuiltin {
                        BadgeView(text: "Built-in")
                    }
                }
                modeSummary
            }
            Spacer(minLength: 0)
        }
    }

    private func infoRow(label: LocalizedStringKey, value: String, monospaced: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .frame(width: 64, alignment: .leading)
            Text(verbatim: value)
                .font(monospaced ? .caption.monospaced() : .caption)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
        }
    }

    @ViewBuilder
    private var modeSummary: some View {
        if let mode = display.currentMode {
            HStack(spacing: 4) {
                Text(mode.resolutionLabel)
                if let refresh = mode.refreshLabel {
                    Text("·")
                        .foregroundStyle(.tertiary)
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
