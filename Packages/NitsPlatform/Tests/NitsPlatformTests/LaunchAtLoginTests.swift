import Foundation
import ServiceManagement
import Testing
@testable import NitsPlatform

@Suite("Launch at login")
@MainActor
struct LaunchAtLoginTests {
    @Test("Enabling writes a LaunchAgent for the app executable")
    func enablingWritesAgent() throws {
        let env = makeEnvironment()
        defer { env.cleanup() }
        let service = env.service()

        try service.setEnabled(true)

        #expect(service.isEnabled)
        let plist = try env.readAgent()
        #expect(plist["Label"] as? String == "com.arthurboss.nits")
        #expect(plist["ProgramArguments"] as? [String] == [env.executablePath])
        #expect(plist["RunAtLoad"] as? Bool == true)
        #expect(plist["LimitLoadToSessionType"] as? String == "Aqua")
        #expect(plist["AssociatedBundleIdentifiers"] as? [String] == ["com.arthurboss.nits"])
        #expect(env.defaults.bool(forKey: "Nits.launchAtLogin.enabled"))
    }

    @Test("Disabling removes the LaunchAgent")
    func disablingRemovesAgent() throws {
        let env = makeEnvironment()
        defer { env.cleanup() }
        let service = env.service()
        try service.setEnabled(true)

        try service.setEnabled(false)

        #expect(!service.isEnabled)
        #expect(!FileManager.default.fileExists(atPath: env.agentURL.path))
        #expect(!env.defaults.bool(forKey: "Nits.launchAtLogin.enabled"))
    }

    @Test("Reconcile migrates an enabled legacy login item")
    func reconcileMigratesLegacyLoginItem() {
        let env = makeEnvironment()
        defer { env.cleanup() }
        var unregistered = false
        let service = env.service(
            legacyStatus: .enabled,
            onUnregister: { unregistered = true }
        )

        service.reconcile()

        #expect(service.isEnabled)
        #expect(unregistered)
        #expect(env.defaults.bool(forKey: "Nits.launchAtLogin.enabled"))
    }

    @Test("Reconcile removes a stray agent when launch at login is off")
    func reconcileRemovesStrayAgent() throws {
        let env = makeEnvironment()
        defer { env.cleanup() }
        try FileManager.default.createDirectory(
            at: env.agentURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data("stray".utf8).write(to: env.agentURL)
        let service = env.service()

        service.reconcile()

        #expect(!service.isEnabled)
    }

    @Test("Reconcile keeps the agent when launch at login is on")
    func reconcileKeepsEnabledAgent() throws {
        let env = makeEnvironment()
        defer { env.cleanup() }
        let service = env.service()
        try service.setEnabled(true)

        service.reconcile()

        #expect(service.isEnabled)
    }

    @Test("Reconcile points the agent at the current executable path")
    func reconcileUpdatesExecutablePath() throws {
        let env = makeEnvironment()
        defer { env.cleanup() }
        let first = env.service(executablePath: "/Applications/Nits.app/Contents/MacOS/Nits")
        try first.setEnabled(true)
        let moved = env.service(executablePath: "/Applications/Other/Nits.app/Contents/MacOS/Nits")

        moved.reconcile()

        let plist = try env.readAgent()
        #expect(plist["ProgramArguments"] as? [String] == ["/Applications/Other/Nits.app/Contents/MacOS/Nits"])
    }

    private struct Environment {
        let root: URL
        let suiteName: String
        let agentURL: URL
        let executablePath: String
        let defaults: UserDefaults

        @MainActor
        func service(
            executablePath: String? = nil,
            legacyStatus: SMAppService.Status = .notRegistered,
            onUnregister: @escaping @MainActor () -> Void = {}
        ) -> LaunchAtLogin {
            LaunchAtLogin(
                defaults: defaults,
                agentURL: agentURL,
                executablePath: executablePath ?? self.executablePath,
                legacyLoginItem: LegacyLoginItem(
                    status: { legacyStatus },
                    unregister: onUnregister
                )
            )
        }

        func readAgent() throws -> [String: Any] {
            let data = try Data(contentsOf: agentURL)
            let plist = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
            guard let dictionary = plist as? [String: Any] else {
                throw CocoaError(.propertyListReadCorrupt)
            }
            return dictionary
        }

        func cleanup() {
            defaults.removePersistentDomain(forName: suiteName)
            try? FileManager.default.removeItem(at: root)
        }
    }

    private func makeEnvironment() -> Environment {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("nits-launch-at-login-\(UUID().uuidString)", isDirectory: true)
        let agentURL = root.appendingPathComponent("com.arthurboss.nits.plist")
        let suiteName = "com.arthurboss.nits.launchAtLoginTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName) ?? .standard
        return Environment(
            root: root,
            suiteName: suiteName,
            agentURL: agentURL,
            executablePath: "/Applications/Nits.app/Contents/MacOS/Nits",
            defaults: defaults
        )
    }
}
