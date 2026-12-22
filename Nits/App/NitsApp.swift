import SwiftUI

@main
struct NitsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            SettingsView()
                .environment(appDelegate.model)
                .environment(appDelegate.brightness)
                .environment(appDelegate.brightnessKeys)
                .environment(appDelegate.sleepPrevention)
        }
    }
}
