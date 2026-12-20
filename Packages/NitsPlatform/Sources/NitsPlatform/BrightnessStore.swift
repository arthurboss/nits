import Foundation
import NitsCore

/// Per-display brightness persistence keyed by `DisplayIdentity.persistenceKey`.
/// Stored as one JSON dictionary so a single atomic write updates the store.
@MainActor
public struct BrightnessStore {
    private static let storageKey = "nits.brightness.settings.v1"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func setting(for persistenceKey: String) -> BrightnessSetting? {
        load()[persistenceKey]
    }

    public func save(_ setting: BrightnessSetting, for persistenceKey: String) {
        var settings = load()
        settings[persistenceKey] = setting
        persist(settings)
    }

    public func remove(for persistenceKey: String) {
        var settings = load()
        settings.removeValue(forKey: persistenceKey)
        persist(settings)
    }

    private func load() -> [String: BrightnessSetting] {
        guard let data = defaults.data(forKey: Self.storageKey),
              let settings = try? JSONDecoder().decode([String: BrightnessSetting].self, from: data)
        else { return [:] }
        return settings
    }

    private func persist(_ settings: [String: BrightnessSetting]) {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: Self.storageKey)
    }
}
