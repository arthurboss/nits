import Foundation
import ServiceManagement

/// Wrapper around the system login item service used by older builds.
public struct LegacyLoginItem {
    public var status: @MainActor () -> SMAppService.Status
    public var unregister: @MainActor () -> Void

    public init(
        status: @escaping @MainActor () -> SMAppService.Status,
        unregister: @escaping @MainActor () -> Void
    ) {
        self.status = status
        self.unregister = unregister
    }

    @MainActor public static let system = LegacyLoginItem(
        status: { SMAppService.mainApp.status },
        unregister: { try? SMAppService.mainApp.unregister() }
    )
}

/// Persists "Launch Nits at login" as a user LaunchAgent.
///
/// Ad-hoc signed builds get a new cdhash on every release, and SMAppService
/// records that cdhash in its login item requirement, so a registration from
/// one version stops matching the next. A LaunchAgent plist points at the app
/// path, which stays stable across updates.
@MainActor
public final class LaunchAtLogin {
    public static let label = "com.arthurboss.nits"
    private static let intentKey = "Nits.launchAtLogin.enabled"

    private let defaults: UserDefaults
    private let fileManager: FileManager
    private let agentURL: URL
    private let executablePath: String
    private let legacyLoginItem: LegacyLoginItem

    public init(
        defaults: UserDefaults = .standard,
        fileManager: FileManager = .default,
        agentURL: URL = LaunchAtLogin.defaultAgentURL(),
        executablePath: String = LaunchAtLogin.defaultExecutablePath(),
        legacyLoginItem: LegacyLoginItem = .system
    ) {
        self.defaults = defaults
        self.fileManager = fileManager
        self.agentURL = agentURL
        self.executablePath = executablePath
        self.legacyLoginItem = legacyLoginItem
    }

    public var isEnabled: Bool {
        fileManager.fileExists(atPath: agentURL.path)
    }

    public func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try writeAgent()
        } else {
            removeAgent()
        }
        defaults.set(enabled, forKey: Self.intentKey)
        legacyLoginItem.unregister()
    }

    /// Migrates a login item registered by an older build and keeps the agent
    /// pointing at the running app.
    public func reconcile() {
        let legacyStatus = legacyLoginItem.status()
        if legacyStatus == .enabled || legacyStatus == .requiresApproval {
            defaults.set(true, forKey: Self.intentKey)
            legacyLoginItem.unregister()
        }
        guard defaults.bool(forKey: Self.intentKey) else {
            removeAgent()
            return
        }
        try? writeAgent()
    }

    public func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    private func writeAgent() throws {
        try fileManager.createDirectory(
            at: agentURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let plist: [String: Any] = [
            "Label": Self.label,
            "ProgramArguments": [executablePath],
            "RunAtLoad": true,
            "LimitLoadToSessionType": "Aqua",
            "AssociatedBundleIdentifiers": ["com.arthurboss.nits"],
        ]
        let data = try PropertyListSerialization.data(
            fromPropertyList: plist,
            format: .xml,
            options: 0
        )
        try data.write(to: agentURL, options: .atomic)
    }

    private func removeAgent() {
        try? fileManager.removeItem(at: agentURL)
    }

    public static func defaultAgentURL() -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents", isDirectory: true)
            .appendingPathComponent("\(label).plist")
    }

    public static func defaultExecutablePath() -> String {
        if let path = Bundle.main.executableURL?.resolvingSymlinksInPath().path {
            return path
        }
        return Bundle.main.bundleURL
            .appendingPathComponent("Contents/MacOS/Nits")
            .path
    }
}
