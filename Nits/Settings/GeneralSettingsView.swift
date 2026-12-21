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
            Section {
                settingsRow(
                    icon: "power",
                    title: "Launch Nits at login",
                    subtitle: "Start automatically when you sign in to this Mac."
                ) {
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
                    .labelsHidden()
                    .toggleStyle(.switch)
                }

                if requiresApproval {
                    HStack(spacing: 12) {
                        IconTile(systemImage: "checkmark.shield", tint: .orange, size: 30)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Approval required in System Settings")
                                .font(.body.weight(.medium))
                            Text("Allow Nits in Login Items, then return here.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Button("Open Login Items…") {
                            launchAtLogin.openLoginItemsSettings()
                        }
                    }
                }

                Label(
                    "Nits lives in the menu bar and starts without a Dock icon. Closing this window keeps Nits running; quit from the menu bar panel or press Command Q.",
                    systemImage: "info.circle"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            } header: {
                Text("Startup")
            }

            Section {
                settingsRow(
                    icon: "shippingbox",
                    title: "Version",
                    subtitle: versionSubtitle
                ) {
                    Button("Check for Updates…") {
                        UpdaterController.shared.checkForUpdates()
                    }
                    .disabled(!UpdaterController.shared.canCheckForUpdates)
                }
            } header: {
                Text("Updates")
            } footer: {
                if UpdaterController.shared.canCheckForUpdates {
                    Text("Nits checks for updates once a day and installs them securely with Sparkle.")
                } else {
                    Text("Update checks are available in official builds.")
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

    private var versionSubtitle: LocalizedStringKey {
        "Nits \(AppVersion.display)"
    }

    private func settingsRow<Accessory: View>(
        icon: String,
        title: LocalizedStringKey,
        subtitle: LocalizedStringKey,
        @ViewBuilder accessory: () -> Accessory
    ) -> some View {
        HStack(spacing: 12) {
            IconTile(systemImage: icon, size: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(.medium))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            accessory()
        }
        .padding(.vertical, 2)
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
