import SwiftUI
import NitsCore
import NitsPlatform

/// Compact resolution and refresh access for the menu-bar panel.
struct ResolutionQuickPicker: View {
    let display: ConnectedDisplay
    let model: DisplayListModel

    private var groups: [ModeGroup] { ModeGroup.groups(from: display.modes) }

    var body: some View {
        Menu {
            ForEach(groups) { group in
                Menu(group.label) {
                    ForEach(group.refreshValues, id: \.self) { refresh in
                        Button {
                            apply(group: group, refresh: refresh)
                        } label: {
                            if isCurrent(group: group, refresh: refresh) {
                                Label(group.refreshLabel(refresh), systemImage: "checkmark")
                            } else {
                                Text(group.refreshLabel(refresh))
                            }
                        }
                    }
                }
            }
        } label: {
            Label("Resolution", systemImage: "rectangle.on.rectangle")
        }
        .fixedSize()
        .disabled(model.resolution.isBusy || groups.isEmpty)
        .help("Change resolution and refresh rate")
        .accessibilityLabel(Text("Resolution and refresh rate for \(display.name)"))
    }

    private func isCurrent(group: ModeGroup, refresh: Double) -> Bool {
        guard let current = display.currentMode else { return false }
        guard current.width == group.width,
              current.height == group.height,
              current.pixelWidth == group.pixelWidth,
              current.pixelHeight == group.pixelHeight
        else { return false }
        let nearest = group.refreshValues.min {
            abs($0 - current.refreshRate) < abs($1 - current.refreshRate)
        }
        return refresh == nearest
    }

    private func apply(group: ModeGroup, refresh: Double) {
        guard let mode = group.mode(for: refresh) else { return }
        Task { await model.resolution.apply(mode, to: display) }
    }
}
