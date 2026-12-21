import AppKit
import NitsCore
import NitsPlatform
import SwiftUI

struct MenuBarPanelView: View {
    var model: DisplayListModel
    var brightness: BrightnessManager
    var closePanel: () -> Void = {}
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()

            if model.builtInDisplay.isBuiltInDisabled {
                builtInBanner
                Divider()
            }

            content
            messageArea

            Divider()
            footer
        }
        .frame(width: MenuBarPanel.panelSize.width, height: MenuBarPanel.panelSize.height)
        .floatingSurface(cornerRadius: 16)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Displays")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Text(displayCountLabel)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private var displayCountLabel: LocalizedStringKey {
        model.displays.count == 1
            ? "1 display connected"
            : "\(model.displays.count) displays connected"
    }

    private var builtInBanner: some View {
        HStack(spacing: 8) {
            Label("Built-in display is off", systemImage: "laptopcomputer.slash")
                .font(.caption)
            Spacer()
            Button("Turn On") {
                Task { await model.builtInDisplay.toggleBuiltIn() }
            }
            .buttonStyle(.borderless)
            .controlSize(.small)
            .help("Turn the built-in display back on")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var content: some View {
        if model.displays.isEmpty {
            ContentUnavailableView {
                Label("No Displays", systemImage: "display.trianglebadge.exclamationmark")
            } description: {
                Text("Connect a display to configure brightness, resolution, and HiDPI.")
            } actions: {
                Button("Refresh") {
                    model.refresh()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(model.displays) { display in
                        DisplayRowView(display: display, model: model, brightness: brightness)
                    }
                }
                .padding(14)
            }
            .frame(maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private var messageArea: some View {
        if let message = model.resolution.errorMessage ?? model.resolution.statusMessage {
            let isError = model.resolution.errorMessage != nil
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: isError ? "exclamationmark.triangle" : "checkmark.circle")
                    .foregroundStyle(isError ? Color.red : Color.secondary)
                Text(verbatim: message)
                    .font(.caption)
                    .foregroundStyle(isError ? Color.red : Color.secondary)
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Button {
                    model.resolution.clearMessages()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Dismiss message")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Button {
                closePanel()
                NSApp.activate()
                openSettings()
            } label: {
                Label("Settings", systemImage: "gearshape")
            }
            .buttonStyle(.borderless)
            .keyboardShortcut(",", modifiers: .command)
            .help("Open Nits settings (Command-Comma)")

            Spacer()

            versionLabel

            Button("Quit") {
                NSApp.terminate(nil)
            }
            .buttonStyle(.borderless)
            .keyboardShortcut("q", modifiers: .command)
            .help("Quit Nits (Command-Q)")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var versionLabel: some View {
        Text(verbatim: "Version \(AppVersion.display)")
            .font(.caption)
            .foregroundStyle(.tertiary)
            .lineLimit(1)
            .accessibilityIdentifier("appVersionLabel")
    }
}

private struct DisplayRowView: View {
    let display: ConnectedDisplay
    let model: DisplayListModel
    let brightness: BrightnessManager

    private var canTurnOffBuiltIn: Bool {
        model.builtInDisplay.canDisableBuiltIn
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            titleRow
            modeLine
            savedModeLine
            BrightnessControlView(
                manager: brightness,
                displayID: display.displayID,
                compact: true
            )
            controlsRow
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .rowSurface(cornerRadius: 12)
        .accessibilityElement(children: .contain)
    }

    private var titleRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(display.name)
                .font(.headline)
                .lineLimit(1)
                .truncationMode(.middle)
                .layoutPriority(1)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 4)
            if display.isMain {
                BadgeView(text: "Main")
            }
            if display.identity.isBuiltin {
                BadgeView(text: "Built-in")
                Button {
                    Task { await model.builtInDisplay.toggleBuiltIn() }
                } label: {
                    Image(systemName: "laptopcomputer.slash")
                }
                .buttonStyle(.borderless)
                .help(
                    canTurnOffBuiltIn
                        ? "Turn off the built-in display"
                        : "Connect an external display to turn off the built-in display."
                )
                .accessibilityLabel("Turn off the built-in display")
                .disabled(!canTurnOffBuiltIn)
            }
        }
    }

    @ViewBuilder
    private var modeLine: some View {
        if let mode = display.currentMode {
            HStack(spacing: 6) {
                Image(systemName: mode.isHiDPI ? "rectangle.inset.filled" : "rectangle")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text(mode.resolutionLabel)
                if let refresh = mode.refreshLabel {
                    Text("·")
                        .foregroundStyle(.secondary)
                    Text(refresh)
                }
            }
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(.secondary)
        } else {
            Label("Mode unavailable", systemImage: "exclamationmark.triangle")
                .font(.subheadline)
                .foregroundStyle(.orange)
        }
    }

    @ViewBuilder
    private var savedModeLine: some View {
        if model.memory.isRemembering(display.identity),
           let saved = model.memory.savedMode(for: display.identity) {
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

    private var controlsRow: some View {
        HStack(spacing: 12) {
            ResolutionQuickPicker(display: display, model: model)

            if model.resolution.availableHiddenMode(for: display) != nil {
                Button {
                    Task { await model.resolution.applyHiddenHiDPI(for: display) }
                } label: {
                    Label("HiDPI", systemImage: "sparkles")
                }
                .buttonStyle(.borderless)
                .help("Apply the hidden HiDPI mode now")
                .disabled(model.resolution.isBusy)
            }

            Spacer()

            if model.resolution.busyDisplayID == display.displayID {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel("Applying display change")
            }
        }
        .font(.caption)
    }
}
