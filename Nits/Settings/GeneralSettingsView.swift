import SwiftUI
import NitsPlatform

struct GeneralSettingsView: View {
    private let launchAtLogin = LaunchAtLogin()

    @State private var launchAtLoginEnabled = false
    @State private var requiresApproval = false
    @State private var errorMessage: String?

    var body: some View {
        Form {
            Section {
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
            }

            Section("Updates") {
                LabeledContent("Version") {
                    Text(appVersion)
                }
                Button("Check for Updates…") {
                    UpdaterController.shared.checkForUpdates()
                }
                .disabled(!UpdaterController.shared.canCheckForUpdates)
            }

            if let errorMessage {
                Section {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
        .task {
            refresh()
        }
    }

    private var appVersion: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
        return "\(short) (\(build))"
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
