import SwiftUI
import NitsPlatform

struct GeneralSettingsView: View {
    private let launchAtLogin = LaunchAtLogin()

    @Environment(\.scenePhase) private var scenePhase
    @State private var launchAtLoginEnabled = false
    @State private var requiresApproval = false
    @State private var errorMessage: String?

    var body: some View {
        Form {
            Section("Startup") {
                Toggle(
                    "Launch Nits at login",
                    isOn: Binding(
                        get: { launchAtLoginEnabled },
                        set: { newValue in
                            launchAtLoginEnabled = newValue
                            updateLaunchAtLogin(newValue)
                        }
                    )
                )

                if requiresApproval {
                    LabeledContent("Approval required in System Settings") {
                        Button("Open Login Items…") {
                            launchAtLogin.openLoginItemsSettings()
                        }
                    }
                }

                Text("Nits lives in the menu bar and starts without a Dock icon. Closing this window keeps Nits running; quit from the menu bar panel or press Command Q.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Updates") {
                LabeledContent("Version") {
                    Text(verbatim: AppVersion.display)
                }

                Button("Check for Updates…") {
                    UpdaterController.shared.checkForUpdates()
                }
                .disabled(!UpdaterController.shared.canCheckForUpdates)

                if !UpdaterController.shared.canCheckForUpdates {
                    Text("Update checks are available in official builds.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                        .textSelection(.enabled)
                }
            }
        }
        .formStyle(.grouped)
        .task {
            refresh()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                refresh()
            }
        }
    }

    private func refresh() {
        launchAtLoginEnabled = launchAtLogin.isEnabled
        requiresApproval = launchAtLogin.requiresApproval
    }

    private func updateLaunchAtLogin(_ enabled: Bool) {
        do {
            try launchAtLogin.setEnabled(enabled)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
        refresh()
    }
}
