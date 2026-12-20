import CoreGraphics
import Foundation
import NitsCore
import Observation

/// Restores the saved mode per display when a display set comes back.
///
/// Only displays the user opted into ("Remember this display's mode") are touched.
/// Ambiguous identities (two identical panels with the same persistence key) are
/// never guessed at. Auto-applied modes use `.forSession`, so a restart falls back
/// to the system's last configuration instead of persisting a wrong guess.
@MainActor
@Observable
public final class DisplayMemoryManager {
    public private(set) var savedModes: [String: SavedDisplayMode] = [:]
    public private(set) var lastError: String?
    public private(set) var isApplying = false
    public private(set) var rememberArrangement: Bool
    public private(set) var ambiguousKeys: Set<String> = []

    private let store: DisplayMemoryStore
    private let defaults: UserDefaults
    private let rememberingKey = "Nits.memory.rememberingDisplays"
    private let arrangementKey = "Nits.memory.rememberArrangement"
    private var rememberingKeys: Set<String>
    private var suppressedUntil: Date?
    private var applyTask: Task<Void, Never>?

    public init(
        store: DisplayMemoryStore = DisplayMemoryStore(),
        defaults: UserDefaults = .standard
    ) {
        self.store = store
        self.defaults = defaults
        self.rememberArrangement = defaults.bool(forKey: arrangementKey)
        self.rememberingKeys = Set(defaults.stringArray(forKey: rememberingKey) ?? [])
        reloadSavedModes()
    }

    /// True while this app's own transaction is in flight, plus a short cooldown so
    /// the reconfiguration callbacks it caused do not loop back into another apply.
    public var suppressesConfigurationEvents: Bool {
        if isApplying { return true }
        if let suppressedUntil { return Date() < suppressedUntil }
        return false
    }

    public func start() {
        reloadSavedModes()
        applyTask?.cancel()
        applyTask = Task { await applySavedModes() }
    }

    public func stop() {
        applyTask?.cancel()
        applyTask = nil
    }

    public func reloadSavedModes() {
        do {
            let document = try store.load()
            savedModes = document.displays.compactMapValues(\.mode)
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    public func isRemembering(_ identity: DisplayIdentity) -> Bool {
        rememberingKeys.contains(identity.persistenceKey)
    }

    public func savedMode(for identity: DisplayIdentity) -> SavedDisplayMode? {
        savedModes[identity.persistenceKey]
    }

    public func setRemembering(_ enabled: Bool, for identity: DisplayIdentity) {
        let key = identity.persistenceKey
        if enabled {
            rememberingKeys.insert(key)
            saveCurrentMode(for: identity, userInitiated: true)
        } else {
            rememberingKeys.remove(key)
        }
        defaults.set(Array(rememberingKeys).sorted(), forKey: rememberingKey)
    }

    public func setRememberArrangement(_ enabled: Bool) {
        rememberArrangement = enabled
        defaults.set(enabled, forKey: arrangementKey)
        if enabled {
            saveArrangement()
        }
    }

    /// Records the mode a display is on now. Only a successful user-initiated
    /// change is ever recorded; the reconnect path calls the apply side instead.
    public func saveCurrentMode(for identity: DisplayIdentity, userInitiated: Bool) {
        guard userInitiated else { return }
        guard let display = DisplayAPI.snapshot().first(where: {
            $0.identity.persistenceKey == identity.persistenceKey
        }), let mode = display.currentMode else {
            return
        }
        do {
            let saved = SavedDisplayMode(mode: mode)
            try store.update { document in
                document.recordMode(saved, for: display.identity)
            }
            savedModes[display.identity.persistenceKey] = saved
            lastError = nil
            if rememberArrangement {
                saveArrangement()
            }
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// Applies saved modes for every eligible display in one transaction.
    public func applySavedModes() async {
        guard !isApplying else { return }

        let displays = DisplayAPI.snapshot().filter {
            $0.isActive && !$0.modes.isEmpty && $0.currentMode != nil
        }
        guard !displays.isEmpty else { return }

        ambiguousKeys = IdentityResolver.ambiguousKeys(for: displays.map(\.identity))

        let document: DisplayMemoryDocument
        do {
            document = try store.load()
        } catch {
            lastError = error.localizedDescription
            return
        }
        savedModes = document.displays.compactMapValues(\.mode)

        var changes: [DisplayModeChange] = []
        for display in displays {
            let key = display.identity.persistenceKey
            guard rememberingKeys.contains(key), !ambiguousKeys.contains(key) else { continue }
            guard let saved = document.displays[key]?.mode,
                  let target = ModeMatcher.match(saved: saved, in: display.modes),
                  let current = display.currentMode
            else { continue }
            guard ModeMatcher.shouldApply(current: current, target: target) else { continue }
            changes.append(DisplayModeChange(displayID: display.displayID, mode: target))
        }

        if rememberArrangement, let layout = document.layout(for: displays.map(\.identity)) {
            for display in displays {
                let key = display.identity.persistenceKey
                guard let savedOrigin = layout.origins[key] else { continue }
                // A mirror target's origin is driven by its source and cannot be set.
                guard CGDisplayIsInMirrorSet(display.displayID) == 0 else { continue }
                let current = DisplayOrigin(
                    x: Int(CGDisplayBounds(display.displayID).origin.x),
                    y: Int(CGDisplayBounds(display.displayID).origin.y)
                )
                guard savedOrigin != current else { continue }
                if let index = changes.firstIndex(where: { $0.displayID == display.displayID }) {
                    let existing = changes[index]
                    changes[index] = DisplayModeChange(
                        displayID: existing.displayID,
                        mode: existing.mode,
                        origin: savedOrigin
                    )
                } else {
                    changes.append(DisplayModeChange(
                        displayID: display.displayID,
                        origin: savedOrigin
                    ))
                }
            }
        }

        guard !changes.isEmpty else { return }

        isApplying = true
        let result = await DisplayTransaction.apply(changes, scope: .forSession)
        isApplying = false
        suppressedUntil = Date().addingTimeInterval(1.5)

        switch result {
        case .success:
            lastError = nil
            syncSavedModes(after: changes)
        case .failure(let error):
            lastError = error.localizedDescription
        }
    }

    /// Re-points saved records at the mode that actually landed. Re-enumeration
    /// renumbers mode IDs, so a restore otherwise leaves the stored ID stale.
    /// Only records whose current mode already satisfies the target are updated;
    /// a timed-out or rejected change keeps the user's saved preference.
    private func syncSavedModes(after changes: [DisplayModeChange]) {
        let modeChanges = changes.filter { $0.mode != nil }
        guard !modeChanges.isEmpty else { return }
        let displays = DisplayAPI.snapshot()
        for change in modeChanges {
            guard let target = change.mode,
                  let display = displays.first(where: { $0.displayID == change.displayID }),
                  let current = display.currentMode,
                  !ModeMatcher.shouldApply(current: current, target: target)
            else { continue }
            let saved = SavedDisplayMode(mode: current)
            guard savedModes[display.identity.persistenceKey] != saved else { continue }
            savedModes[display.identity.persistenceKey] = saved
            do {
                try store.update { document in
                    document.recordMode(saved, for: display.identity)
                }
                lastError = nil
            } catch {
                lastError = error.localizedDescription
            }
        }
    }

    public func handleConfigurationChange() async {
        reloadSavedModes()
        await applySavedModes()
        if rememberArrangement, !isApplying {
            saveArrangement()
        }
    }

    public func saveArrangement() {
        let displays = DisplayAPI.snapshot().filter { $0.isActive }
        guard !displays.isEmpty else { return }
        do {
            try store.update { document in
                recordOrigins(in: &document, displays: displays)
            }
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func recordOrigins(
        in document: inout DisplayMemoryDocument,
        displays: [ConnectedDisplay]
    ) {
        var origins: [String: DisplayOrigin] = [:]
        var mainKey: String?
        for display in displays {
            let key = display.identity.persistenceKey
            let bounds = CGDisplayBounds(display.displayID)
            origins[key] = DisplayOrigin(
                x: Int(bounds.origin.x),
                y: Int(bounds.origin.y)
            )
            if display.isMain { mainKey = key }
        }
        _ = document.recordLayout(
            for: displays.map(\.identity),
            origins: origins,
            mainDisplayKey: mainKey
        )
    }
}
