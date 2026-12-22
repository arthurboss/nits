import SwiftUI
import NitsPlatform

struct GeneralSettingsView: View {
    private let launchAtLogin = LaunchAtLogin()

    @Environment(\.scenePhase) private var scenePhase
    @Environment(BrightnessKeyMonitor.self) private var brightnessKeys
    @Environment(DisplaySleepPrevention.self) private var sleepPrevention
    @State private var launchAtLoginEnabled = false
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
                    icon: "sun.max",
                    title: "Keep display awake",
                    subtitle: "Prevent the display from sleeping while Nits is running."
                ) {
                    Toggle(
                        "Keep display awake",
                        isOn: Binding(
                            get: { sleepPrevention.isEnabled },
                            set: { sleepPrevention.setEnabled($0) }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                }

                if let message = sleepPrevention.statusMessage {
                    Label(message, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                Label(
                    "The display stays awake while this is on, and the setting is remembered across launches and updates.",
                    systemImage: "info.circle"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            } header: {
                Text("Display")
            }

            Section {
                BrightnessKeyAccessRow(monitor: brightnessKeys)

                Label(
                    "Accessibility access lets Nits use its own 2% steps. Nits is ad-hoc signed, so macOS may ask you to re-enable it after an update.",
                    systemImage: "info.circle"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            } header: {
                Text("Keyboard")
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
