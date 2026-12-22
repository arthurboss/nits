import AppKit
import NitsCore
import NitsPlatform
import SwiftUI

struct MenuBarPanelView: View {
    var model: DisplayListModel
    var brightness: BrightnessManager
    var brightnessKeys: BrightnessKeyMonitor
    var sleepPrevention: DisplaySleepPrevention
    var maxContentHeight: CGFloat
    var closePanel: () -> Void = {}
    var onHeightChange: (CGFloat) -> Void = { _ in }
    @Environment(\.openSettings) private var openSettings

    @State private var expandedDisplayIDs: Set<CGDirectDisplayID> = []
    @State private var contentHeight: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            header
            panelDivider

            keepAwakeRow
            panelDivider

            if model.builtInDisplay.isBuiltInDisabled {
                builtInBanner
                panelDivider
            }

            content
            messageArea

            panelDivider
            BrightnessKeyAccessRow(monitor: brightnessKeys, style: .panel)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            panelDivider
            footer
        }
        .frame(width: MenuBarPanel.panelWidth)
        .fixedSize(horizontal: false, vertical: true)
        .floatingSurface(cornerRadius: 20)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { height in
            onHeightChange(height)
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text("Displays")
                .font(.system(size: 15, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            BadgeView(text: displayCountLabel)
            Spacer()
            if !model.displays.isEmpty {
                Button {
                    toggleAllExpanded()
                } label: {
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .background(Color.primary.opacity(0.06), in: Circle())
                }
                .buttonStyle(.plain)
                .help(allExpanded ? "Collapse all displays" : "Expand all displays")
                .accessibilityLabel(allExpanded ? "Collapse all displays" : "Expand all displays")
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private var panelDivider: some View {
        Divider().opacity(0.7)
    }

    private var keepAwakeRow: some View {
        HStack(spacing: 10) {
            IconTile(
                systemImage: sleepPrevention.isEnabled ? "sun.max.fill" : "moon.zzz",
                tint: sleepPrevention.isEnabled ? .orange : .secondary,
                size: 28
            )
            VStack(alignment: .leading, spacing: 1) {
                Text("Keep Display Awake")
                    .font(.system(size: 13, weight: .medium))
                keepAwakeStatus
                    .font(.caption)
            }
            Spacer(minLength: 8)
            Toggle("Keep display awake", isOn: keepAwakeBinding)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .accessibilityIdentifier("keepDisplayAwakeToggle")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .rowSurface(cornerRadius: 12)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var keepAwakeStatus: some View {
        if !sleepPrevention.isEnabled, let message = sleepPrevention.statusMessage {
            Text(verbatim: message)
                .foregroundStyle(.red)
        } else if sleepPrevention.isEnabled {
            Text("Display stays awake")
                .foregroundStyle(.secondary)
        } else {
            Text("Display can sleep")
                .foregroundStyle(.secondary)
        }
    }

    private var keepAwakeBinding: Binding<Bool> {
        Binding(
            get: { sleepPrevention.isEnabled },
            set: { sleepPrevention.setEnabled($0) }
        )
    }

    private var displayCountLabel: LocalizedStringKey {
        model.displays.count == 1
            ? "1 display"
            : "\(model.displays.count) displays"
    }

    private var allExpanded: Bool {
        !model.displays.isEmpty
            && model.displays.allSatisfy { expandedDisplayIDs.contains($0.displayID) }
    }

    private func toggleAllExpanded() {
        if allExpanded {
            expandedDisplayIDs.removeAll()
        } else {
            expandedDisplayIDs.formUnion(model.displays.map(\.displayID))
        }
    }

    private func expansionBinding(for displayID: CGDirectDisplayID) -> Binding<Bool> {
        Binding(
            get: { expandedDisplayIDs.contains(displayID) },
            set: { isExpanded in
                if isExpanded {
                    expandedDisplayIDs.insert(displayID)
                } else {
                    expandedDisplayIDs.remove(displayID)
                }
            }
        )
    }

    private var builtInBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "laptopcomputer.slash")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("Built-in display is off")
                .font(.caption.weight(.medium))
            Spacer()
            Button("Turn On") {
                Task { await model.builtInDisplay.toggleBuiltIn() }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("Turn the built-in display back on")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var content: some View {
        if model.displays.isEmpty {
            emptyState
        } else if contentHeight > maxContentHeight {
            ScrollView(.vertical) {
                cards
            }
            .frame(height: maxContentHeight)
        } else {
            cards
        }
    }

    private var cards: some View {
        VStack(spacing: 10) {
            ForEach(model.displays) { display in
                DisplayCardView(
                    display: display,
                    model: model,
                    brightness: brightness,
                    isExpanded: expansionBinding(for: display.displayID)
                )
            }
        }
        .padding(12)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { height in
            contentHeight = height
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            IconTile(systemImage: "display.trianglebadge.exclamationmark", tint: .secondary, size: 44)
            Text("No Displays")
                .font(.headline)
            Text("Connect a display to configure brightness, resolution, and HiDPI.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Refresh") {
                model.refresh()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .padding(.top, 2)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var messageArea: some View {
        if let message = model.resolution.errorMessage ?? model.resolution.statusMessage {
            let isError = model.resolution.errorMessage != nil
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(isError ? Color.red : Color.green)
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
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                (isError ? Color.red : Color.primary).opacity(isError ? 0.08 : 0.045),
                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
            )
            .padding(.horizontal, 12)
            .padding(.bottom, 10)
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
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    private var versionLabel: some View {
        Text(verbatim: "Version \(AppVersion.display)")
            .font(.caption2)
            .foregroundStyle(.tertiary)
            .lineLimit(1)
            .accessibilityIdentifier("appVersionLabel")
    }
}
