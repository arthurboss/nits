import SwiftUI
import NitsCore
import NitsPlatform

/// Collapsible per-display card for the menu-bar panel.
///
/// Collapsed shows the essentials: display identity, current mode and the
/// brightness slider. Expanding reveals the less frequent controls.
struct DisplayCardView: View {
    let display: ConnectedDisplay
    var model: DisplayListModel
    var brightness: BrightnessManager
    @Binding var isExpanded: Bool

    private var canTurnOffBuiltIn: Bool {
        model.builtInDisplay.canDisableBuiltIn
    }

    private var glyphName: String {
        display.identity.isBuiltin ? "laptopcomputer" : "display"
    }

    private var builtInActionTitle: LocalizedStringKey {
        model.builtInDisplay.isBuiltInDisabled ? "Turn on built-in display" : "Turn off built-in display"
    }

    private var builtInActionIcon: String {
        model.builtInDisplay.isBuiltInDisabled ? "laptopcomputer" : "laptopcomputer.slash"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            BrightnessSliderRow(manager: brightness, displayID: display.displayID)

            if isExpanded {
                expandedContent
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .rowSurface(cornerRadius: 14)
        .accessibilityElement(children: .contain)
    }

    private var header: some View {
        HStack(spacing: 10) {
            IconTile(systemImage: glyphName, size: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(display.name)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .layoutPriority(1)
                    if display.isMain {
                        BadgeView(text: "Main", style: .accent)
                    }
                    if display.identity.isBuiltin {
                        BadgeView(text: "Built-in")
                    }
                }
                modeLine
            }

            Spacer(minLength: 4)

            Button {
                isExpanded.toggle()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    .animation(.snappy(duration: 0.18), value: isExpanded)
                    .frame(width: 24, height: 24)
                    .background(Color.primary.opacity(0.06), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(isExpanded ? "Hide details" : "Show details")
            .accessibilityLabel(isExpanded ? "Hide details for \(display.name)" : "Show details for \(display.name)")
        }
    }

    @ViewBuilder
    private var modeLine: some View {
        if let mode = display.currentMode {
            HStack(spacing: 5) {
                Image(systemName: mode.isHiDPI ? "rectangle.inset.filled" : "rectangle")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text(mode.resolutionLabel)
                if let refresh = mode.refreshLabel {
                    Text("·")
                        .foregroundStyle(.tertiary)
                    Text(refresh)
                }
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
            .lineLimit(1)
        } else {
            Label("Mode unavailable", systemImage: "exclamationmark.triangle")
                .font(.caption)
                .foregroundStyle(.orange)
        }
    }

    private var expandedContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider().opacity(0.6)
            controlsRow
            if let state = brightness.state(for: display.displayID) {
                BrightnessActionsView(manager: brightness, displayID: display.displayID)
                BrightnessRouteNoteView(state: state)
            }
            savedModeLine
            if display.identity.isBuiltin {
                builtInRow
            }
        }
    }

    private var controlsRow: some View {
        HStack(spacing: 8) {
            ResolutionQuickPicker(display: display, model: model)

            if model.resolution.availableHiddenMode(for: display) != nil {
                Button {
                    Task { await model.resolution.applyHiddenHiDPI(for: display) }
                } label: {
                    Label("HiDPI", systemImage: "sparkles")
                }
                .help("Apply the hidden HiDPI mode now")
                .disabled(model.resolution.isBusy)
            }

            Spacer(minLength: 0)

            if model.resolution.busyDisplayID == display.displayID {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel("Applying display change")
            }
        }
        .controlSize(.regular)
        .buttonStyle(.bordered)
    }

    @ViewBuilder
    private var savedModeLine: some View {
        if model.memory.isRemembering(display.identity),
           let saved = model.memory.savedMode(for: display.identity) {
            HStack(spacing: 6) {
                Image(systemName: "bookmark.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                if let refresh = saved.refreshLabel {
                    Text("Saved: \(saved.resolutionLabel) · \(refresh)")
                } else {
                    Text("Saved: \(saved.resolutionLabel)")
                }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
    }

    private var builtInRow: some View {
        Button {
            Task { await model.builtInDisplay.toggleBuiltIn() }
        } label: {
            Label(builtInActionTitle, systemImage: builtInActionIcon)
        }
        .controlSize(.regular)
        .buttonStyle(.bordered)
        .disabled(!model.builtInDisplay.isBuiltInDisabled && !canTurnOffBuiltIn)
        .help(
            model.builtInDisplay.isBuiltInDisabled
                ? "Turn the built-in display back on"
                : (canTurnOffBuiltIn
                    ? "Turn off the built-in display"
                    : "Connect an external display to turn off the built-in display.")
        )
        .accessibilityLabel(Text(builtInActionTitle))
    }
}
