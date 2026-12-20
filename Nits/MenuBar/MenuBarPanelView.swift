import SwiftUI
import NitsCore
import NitsPlatform

struct MenuBarPanelView: View {
    var model: DisplayListModel
    var brightness: BrightnessManager
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Displays")
                    .font(.headline)
                Spacer()
                Text("\(model.displays.count) connected")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            Divider()

            if model.builtInDisplay.isBuiltInDisabled {
                HStack {
                    Label("Built-in display is off", systemImage: "laptopcomputer.slash")
                        .font(.caption)
                    Spacer()
                    Button("Turn On") {
                        Task { await model.builtInDisplay.toggleBuiltIn() }
                    }
                    .buttonStyle(.borderless)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)

                Divider()
            }

            if model.displays.isEmpty {
                ContentUnavailableView(
                    "No Displays",
                    systemImage: "display.trianglebadge.exclamationmark",
                    description: Text("Connect a display to configure it.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(model.displays) { display in
                            DisplayRowView(display: display, model: model, brightness: brightness)
                        }
                    }
                    .padding(12)
                }
            }

            if let message = model.resolution.errorMessage ?? model.resolution.statusMessage {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(model.resolution.errorMessage == nil ? Color.secondary : Color.red)
                    .lineLimit(3)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 6)
            }

            Divider()

            HStack {
                Button {
                    NSApp.activate()
                    openSettings()
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
                .buttonStyle(.borderless)
                Spacer()
                Button("Quit") {
                    NSApp.terminate(nil)
                }
                .buttonStyle(.borderless)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
        .frame(width: MenuBarPanel.panelSize.width, height: MenuBarPanel.panelSize.height)
    }
}

private struct DisplayRowView: View {
    let display: ConnectedDisplay
    let model: DisplayListModel
    let brightness: BrightnessManager

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(display.name)
                    .font(.headline)
                    .lineLimit(1)
                Spacer()
                if display.isMain {
                    Badge(text: "Main")
                }
                if display.identity.isBuiltin {
                    Badge(text: "Built-in")
                    Button {
                        Task { await model.builtInDisplay.toggleBuiltIn() }
                    } label: {
                        Image(systemName: "laptopcomputer.slash")
                    }
                    .buttonStyle(.borderless)
                    .help("Turn off the built-in display")
                    .disabled(!model.builtInDisplay.canToggle)
                }
            }

            if let mode = display.currentMode {
                HStack(spacing: 6) {
                    Text(mode.resolutionLabel)
                    if let refresh = mode.refreshLabel {
                        Text("·")
                        Text(refresh)
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            } else {
                Text("Mode unavailable")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            if model.memory.isRemembering(display.identity),
               let saved = model.memory.savedMode(for: display.identity) {
                Text("Saved: \(saved.resolutionLabel)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 6) {
                Text("\(display.modes.count) modes")
                Text("·")
                Text(display.identity.persistenceKey)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .font(.caption)
            .foregroundStyle(.tertiary)

            BrightnessControlView(
                manager: brightness,
                displayID: display.displayID,
                compact: true
            )

            HStack(spacing: 10) {
                ResolutionQuickPicker(display: display, model: model)
                if model.resolution.availableHiddenMode(for: display) != nil {
                    Button {
                        Task { await model.resolution.applyHiddenHiDPI(for: display) }
                    } label: {
                        Label("HiDPI", systemImage: "sparkles")
                    }
                    .buttonStyle(.borderless)
                    .disabled(model.resolution.isBusy)
                }
                Spacer()
                if model.resolution.busyDisplayID == display.displayID {
                    ProgressView()
                        .controlSize(.small)
                }
            }
            .font(.caption)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
        }
    }
}

private struct Badge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.secondary.opacity(0.15), in: Capsule())
    }
}
