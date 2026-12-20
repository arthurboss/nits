import SwiftUI
import NitsCore
import NitsPlatform

struct BuiltInDisplayControls: View {
    var controller: BuiltInDisplayController
    @State private var confirmingDisable = false

    var body: some View {
        Section {
            Toggle(
                isOn: Binding(
                    get: { controller.isBuiltInDisabled },
                    set: { wantsOff in
                        if wantsOff, controller.caution == .m3PortableReconnectRisk {
                            confirmingDisable = true
                        } else {
                            Task { await controller.toggleBuiltIn() }
                        }
                    }
                )
            ) {
                Label("Built-in display is off", systemImage: "laptopcomputer.slash")
            }
            .disabled(!controller.canToggle)
            .help("Keeps the Mac awake with the lid open while the built-in panel is off.")

            Text("Requires at least one external display. The built-in returns when the external disconnects or Nits quits.")
                .font(.caption)
                .foregroundStyle(.secondary)

            if controller.isBuiltInDisabled {
                LabeledContent("Built-in display is off") {
                    Button("Turn On") {
                        Task { await controller.toggleBuiltIn() }
                    }
                    .help("Turn the built-in display back on")
                }
            }

            if let warning = controller.caution.warningText {
                Label(warning, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            if let error = controller.lastError {
                Label(error, systemImage: "exclamationmark.octagon")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        } header: {
            Text("Built-in Display")
        } footer: {
            if !controller.canToggle {
                Text(
                    controller.isSupported
                        ? "The required system interface is unavailable on this macOS build."
                        : "This feature requires an Apple Silicon Mac."
                )
            }
        }

        Section {
            Toggle(
                "Turn off built-in when an external display connects",
                isOn: Binding(
                    get: { controller.autoTurnOffBuiltIn },
                    set: { controller.setAutoTurnOffBuiltIn($0) }
                )
            )
            .disabled(!controller.canToggle)

            Label(
                "AirPlay, Sidecar, DisplayLink and virtual displays are ignored. At least one physical external display must be active.",
                systemImage: "info.circle"
            )
            .font(.caption)
            .foregroundStyle(.secondary)
        } header: {
            Text("Automation")
        } footer: {
            Text("Off by default. The built-in returns when the external display is disconnected, when Nits quits, or after wake.")
        }
        .confirmationDialog(
            "Turn off the built-in display?",
            isPresented: $confirmingDisable,
            titleVisibility: .visible
        ) {
            Button("Turn Off Display", role: .destructive) {
                Task { await controller.toggleBuiltIn() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(controller.caution.warningText ?? "")
        }
        .task {
            controller.refresh()
        }
    }
}
