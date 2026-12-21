import Foundation
import SwiftUI
import NitsCore
import NitsPlatform

struct ResolutionControls: View {
    let display: ConnectedDisplay
    @Environment(DisplayListModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ModeSelectionControls(display: display)
            Divider().opacity(0.6)
            HiDPIControls(display: display)
        }
    }
}

/// Coalesced modes that share a logical size and HiDPI flag.
struct ModeGroup: Identifiable, Hashable {
    let width: Int
    let height: Int
    let isHiDPI: Bool
    let isNative: Bool
    let modes: [ModeDescriptor]

    var id: String { "\(width)x\(height)-\(pixelWidth)x\(pixelHeight)" }

    var label: String {
        var value = "\(width) × \(height)"
        if isHiDPI { value += " HiDPI" }
        if isNative { value += " · Native" }
        return value
    }

    var pixelWidth: Int { modes.first?.pixelWidth ?? width }
    var pixelHeight: Int { modes.first?.pixelHeight ?? height }

    var refreshValues: [Double] {
        Set(modes.map(\.refreshRate)).sorted { $0 > $1 }
    }

    func refreshLabel(_ refresh: Double) -> String {
        if refresh <= 0 { return String(localized: "Default") }
        return modes.first(where: { $0.refreshRate == refresh })?.refreshLabel ?? "\(refresh) Hz"
    }

    /// The mode for a refresh choice. An explicit "Default" maps to the mode
    /// that reports no rate, rather than the matcher's wildcard choice.
    func mode(for refresh: Double) -> ModeDescriptor? {
        if refresh <= 0, let unknown = modes.first(where: { $0.refreshRate <= 0 }) {
            return unknown
        }
        let request = ModeMatchRequest(
            width: width,
            height: height,
            pixelWidth: pixelWidth,
            pixelHeight: pixelHeight,
            refreshRate: refresh
        )
        return ModeMatcher.match(request, in: modes)
    }

    static func groups(from modes: [ModeDescriptor]) -> [ModeGroup] {
        let maxArea = modes.map { $0.pixelWidth * $0.pixelHeight }.max() ?? 0
        var order: [String] = []
        var buckets: [String: [ModeDescriptor]] = [:]
        for mode in modes {
            let key = "\(mode.width)x\(mode.height)-\(mode.pixelWidth)x\(mode.pixelHeight)"
            if buckets[key] == nil { order.append(key) }
            buckets[key, default: []].append(mode)
        }
        return order.compactMap { key in
            guard let groupModes = buckets[key], let first = groupModes.first else { return nil }
            return ModeGroup(
                width: first.width,
                height: first.height,
                isHiDPI: first.isHiDPI,
                isNative: first.pixelWidth * first.pixelHeight >= maxArea,
                modes: groupModes
            )
        }
    }
}

private struct ModeSelectionControls: View {
    let display: ConnectedDisplay
    @Environment(DisplayListModel.self) private var model

    @State private var selectedGroupID: String?
    @State private var selectedRefresh: Double?

    private var groups: [ModeGroup] { ModeGroup.groups(from: display.modes) }

    private var selectedGroup: ModeGroup? {
        groups.first { $0.id == selectedGroupID }
    }

    private var matchedMode: ModeDescriptor? {
        selectedGroup?.mode(for: selectedRefresh ?? 0)
    }

    private var canApply: Bool {
        guard let matchedMode, !model.resolution.isBusy else { return false }
        return matchedMode != display.currentMode
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if groups.isEmpty {
                Label("This display reports no usable modes.", systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.orange)
            } else {
                LabeledContent("Resolution") {
                    Picker("Resolution", selection: $selectedGroupID) {
                        ForEach(groups) { group in
                            Text(group.label).tag(Optional(group.id))
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .accessibilityLabel("Resolution")
                }

                if let group = selectedGroup, group.refreshValues.count > 1 {
                    LabeledContent("Refresh rate") {
                        Picker("Refresh rate", selection: $selectedRefresh) {
                            ForEach(group.refreshValues, id: \.self) { refresh in
                                Text(group.refreshLabel(refresh)).tag(Optional(refresh))
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .accessibilityLabel("Refresh rate")
                    }
                }
            }

            HStack(spacing: 10) {
                currentLine
                Spacer(minLength: 8)
                Button("Apply") {
                    guard let matchedMode else { return }
                    Task { await model.resolution.apply(matchedMode, to: display) }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(!canApply)
                .help("Apply the selected resolution and refresh rate")
                .accessibilityLabel("Apply resolution")
            }
        }
        .task { syncSelection() }
        .onChange(of: display.currentMode) { _, _ in syncSelection() }
        .onChange(of: selectedGroupID) { _, newValue in
            guard let group = groups.first(where: { $0.id == newValue }) else { return }
            if let selectedRefresh, group.refreshValues.contains(selectedRefresh) { return }
            selectedRefresh = group.refreshValues.first
        }
    }

    @ViewBuilder
    private var currentLine: some View {
        if let current = display.currentMode {
            HStack(spacing: 4) {
                Text("Current:")
                Text(current.resolutionLabel)
                if let refresh = current.refreshLabel {
                    Text("·")
                    Text(refresh)
                }
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        } else {
            Label("Current mode unavailable", systemImage: "exclamationmark.triangle")
                .font(.caption)
                .foregroundStyle(.orange)
        }
    }

    private func syncSelection() {
        guard let current = display.currentMode else { return }
        guard let group = groups.first(where: {
            $0.width == current.width
                && $0.height == current.height
                && $0.pixelWidth == current.pixelWidth
                && $0.pixelHeight == current.pixelHeight
        }) else { return }
        selectedGroupID = group.id
        selectedRefresh = current.refreshRate
    }
}

private struct HiDPIControls: View {
    let display: ConnectedDisplay
    @Environment(DisplayListModel.self) private var model

    @State private var showCustomEditor = false

    private var overrideState: OverrideFileState {
        model.resolution.inspectOverride(for: display)
    }

    private var isManaged: Bool { overrideState.ownership == .managedByNits }
    private var isForeign: Bool { overrideState.ownership == .foreign }
    private var hiddenMode: ModeDescriptor? { model.resolution.availableHiddenMode(for: display) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Label("HiDPI", systemImage: "sparkles")
                    .font(.headline)
                Spacer()
                if isManaged {
                    BadgeView(text: "Override installed", style: .accent)
                }
            }

            Toggle(
                "Persistent HiDPI override",
                isOn: Binding(
                    get: { isManaged },
                    set: { enabled in
                        Task {
                            if enabled {
                                await model.resolution.installStandardOverride(for: display)
                            } else {
                                await model.resolution.removeOverride(for: display)
                            }
                        }
                    }
                )
            )
            .disabled(model.resolution.isBusy || isForeign)
            .help("Write a display override so macOS keeps offering HiDPI modes after a reconnect.")

            Text("Applies to every display with vendor \(display.identity.vendor) and product \(display.identity.model). Requires one administrator authorization; the display blinks for about a second while macOS re-enumerates.")
                .font(.caption)
                .foregroundStyle(.secondary)

            if !model.resolution.canSoftReconnect() {
                Text("A soft reconnect needs at least two active displays; otherwise disconnect and reconnect the display, or reboot, to apply the override.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if isForeign {
                Label(
                    "An override from another app exists at \(overrideState.path). Nits will not change it.",
                    systemImage: "exclamationmark.triangle"
                )
                .font(.caption)
                .foregroundStyle(.orange)
            }

            if let hiddenMode {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Button("Apply HiDPI now") {
                        Task { await model.resolution.applyHiddenHiDPI(for: display) }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(model.resolution.isBusy)
                    .help("Apply the already-available hidden HiDPI mode without administrator access")
                    Text("A hidden \(hiddenMode.resolutionLabel) mode is already available; applying it does not need administrator access.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            DisclosureGroup("Custom resolution override…", isExpanded: $showCustomEditor) {
                CustomResolutionEditor(display: display)
            }
        }
    }
}

private struct CustomResolutionEditor: View {
    let display: ConnectedDisplay
    @Environment(DisplayListModel.self) private var model

    @State private var rows: [EditableSize] = []
    @State private var format: ScaleResolutionFormat = .standard12
    @State private var productName: String = ""

    private var isManaged: Bool {
        model.resolution.inspectOverride(for: display).ownership == .managedByNits
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach($rows) { $row in
                HStack {
                    TextField("Width", value: $row.width, format: .number)
                        .frame(width: 76)
                        .accessibilityLabel("Logical width")
                    Text("×")
                    TextField("Height", value: $row.height, format: .number)
                        .frame(width: 76)
                        .accessibilityLabel("Logical height")
                    Text("pt")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(role: .destructive) {
                        rows.removeAll { $0.id == row.id }
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Remove resolution")
                }
            }

            HStack {
                Button {
                    rows.append(EditableSize())
                } label: {
                    Label("Add Resolution", systemImage: "plus")
                }
                Spacer()
                Picker("Entry format", selection: $format) {
                    ForEach(ScaleResolutionFormat.allCases, id: \.self) { format in
                        Text(format.displayName).tag(format)
                    }
                }
                .frame(maxWidth: 190)
                .help("Size of each scale-resolutions entry; 12-byte is the most common")
            }

            TextField("Display product name", text: $productName)
                .accessibilityLabel("Display product name")

            HStack {
                Button("Install Override…") {
                    let sizes = rows.compactMap { $0.logicalResolution }
                    let name = productName.trimmingCharacters(in: .whitespacesAndNewlines)
                    Task {
                        await model.resolution.installOverride(
                            for: display,
                            logicalSizes: sizes,
                            format: format,
                            productName: name.isEmpty ? nil : name
                        )
                    }
                }
                .disabled(model.resolution.isBusy || rows.isEmpty)
                .buttonStyle(.borderedProminent)
                .help("Write the override with a one-time administrator prompt")

                Button("Revert Override", role: .destructive) {
                    Task { await model.resolution.removeOverride(for: display) }
                }
                .disabled(model.resolution.isBusy || !isManaged)
                .help("Remove the override Nits wrote for this display model")
            }

            Text("Sizes are logical points; the override stores 2× backing pixels. It applies to every display with this vendor and product model.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.top, 4)
        .task { populate() }
    }

    private func populate() {
        guard rows.isEmpty else { return }
        productName = display.name
        let native = model.resolution.nativeLogicalSize(for: display)
        let sizes: [LogicalResolution]
        if let native {
            sizes = HiDPIOverride.standardLogicalSizes(
                nativeWidth: native.width,
                nativeHeight: native.height
            )
        } else if let current = display.currentMode {
            sizes = [LogicalResolution(width: current.width, height: current.height)]
        } else {
            sizes = []
        }
        rows = sizes.map { EditableSize(width: $0.width, height: $0.height) }
    }
}

private struct EditableSize: Identifiable {
    let id = UUID()
    var width: Int
    var height: Int

    init(width: Int = 1920, height: Int = 1080) {
        self.width = width
        self.height = height
    }

    var logicalResolution: LogicalResolution? {
        guard width > 0, height > 0 else { return nil }
        return LogicalResolution(width: width, height: height)
    }
}

struct ResolutionStatusView: View {
    @Environment(DisplayListModel.self) private var model

    var body: some View {
        if let error = model.resolution.errorMessage {
            messageRow(error, systemImage: "exclamationmark.triangle.fill", isError: true)
        } else if let status = model.resolution.statusMessage {
            messageRow(status, systemImage: "checkmark.circle.fill", isError: false)
        }
    }

    private func messageRow(_ message: String, systemImage: String, isError: Bool) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: systemImage)
                .font(.caption)
                .foregroundStyle(isError ? Color.red : Color.green)
            Text(verbatim: message)
                .font(.caption)
                .foregroundStyle(isError ? Color.red : Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)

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
    }
}
