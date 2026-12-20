import Foundation

/// A display origin in points, kept platform-free so the store can be tested without
/// CoreGraphics.
public struct DisplayOrigin: Codable, Hashable, Sendable {
    public var x: Int
    public var y: Int

    public init(x: Int, y: Int) {
        self.x = x
        self.y = y
    }
}

/// Everything remembered about one panel.
public struct SavedDisplayRecord: Codable, Hashable, Sendable, Identifiable {
    public var identity: DisplayIdentity
    public var mode: SavedDisplayMode?
    public var origin: DisplayOrigin?
    public var lastSeen: Date

    public init(
        identity: DisplayIdentity,
        mode: SavedDisplayMode? = nil,
        origin: DisplayOrigin? = nil,
        lastSeen: Date = Date()
    ) {
        self.identity = identity
        self.mode = mode
        self.origin = origin
        self.lastSeen = lastSeen
    }

    public var id: String { identity.persistenceKey }
}

/// The arrangement of one set of displays, keyed by the sorted persistence keys.
public struct SavedLayout: Codable, Hashable, Sendable {
    public var key: String
    public var displayKeys: [String]
    public var origins: [String: DisplayOrigin]
    public var mainDisplayKey: String?
    public var lastSeen: Date

    public init(
        displayKeys: [String],
        origins: [String: DisplayOrigin] = [:],
        mainDisplayKey: String? = nil,
        lastSeen: Date = Date()
    ) {
        let sorted = displayKeys.sorted()
        self.key = Self.key(for: sorted)
        self.displayKeys = sorted
        self.origins = origins
        self.mainDisplayKey = mainDisplayKey
        self.lastSeen = lastSeen
    }

    /// Stable key for a display set. Order does not matter: two displays docked in a
    /// different order are the same desk.
    public static func key(for displayKeys: [String]) -> String {
        displayKeys.sorted().joined(separator: "|")
    }
}

public enum LayoutStoreError: Error, Equatable, Sendable, LocalizedError {
    case unsupportedSchemaVersion(Int)
    case corruptStore(String)
    case writeFailed(String)

    public var errorDescription: String? {
        switch self {
        case .unsupportedSchemaVersion(let version):
            return "Display memory was written by a newer version (schema \(version))."
        case .corruptStore(let detail):
            return "Display memory could not be read: \(detail)"
        case .writeFailed(let detail):
            return "Display memory could not be saved: \(detail)"
        }
    }
}

/// The persisted document. Schema 1 stores dictionaries keyed by `persistenceKey`;
/// schema 0 (the pre-versioned format) stored a bare array of records.
public struct DisplayMemoryDocument: Codable, Sendable, Equatable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var displays: [String: SavedDisplayRecord]
    public var layouts: [String: SavedLayout]
    public var lastSaved: Date?

    public init(
        schemaVersion: Int = Self.currentSchemaVersion,
        displays: [String: SavedDisplayRecord] = [:],
        layouts: [String: SavedLayout] = [:],
        lastSaved: Date? = nil
    ) {
        self.schemaVersion = schemaVersion
        self.displays = displays
        self.layouts = layouts
        self.lastSaved = lastSaved
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, displays, layouts, lastSaved
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let version = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 0
        guard version <= Self.currentSchemaVersion else {
            throw LayoutStoreError.unsupportedSchemaVersion(version)
        }

        schemaVersion = Self.currentSchemaVersion
        if version == 0 {
            displays = try Self.decodeLegacyDisplays(from: container)
        } else {
            displays = try container.decodeIfPresent([String: SavedDisplayRecord].self, forKey: .displays) ?? [:]
        }
        layouts = try container.decodeIfPresent([String: SavedLayout].self, forKey: .layouts) ?? [:]
        lastSaved = try container.decodeIfPresent(Date.self, forKey: .lastSaved)
    }

    /// Schema 0 wrote `displays` as an array (and may be a dictionary in hand-edited
    /// files). Both decode into the same map.
    private static func decodeLegacyDisplays(
        from container: KeyedDecodingContainer<CodingKeys>
    ) throws -> [String: SavedDisplayRecord] {
        if let map = try? container.decode([String: SavedDisplayRecord].self, forKey: .displays) {
            return map
        }
        if let array = try? container.decode([SavedDisplayRecord].self, forKey: .displays) {
            return array.reduce(into: [:]) { result, record in
                result[record.id] = record
            }
        }
        if container.contains(.displays) {
            throw LayoutStoreError.corruptStore("unrecognized displays collection")
        }
        return [:]
    }
}

public extension DisplayMemoryDocument {
    func savedMode(for identity: DisplayIdentity, ambiguousKeys: Set<String> = []) -> SavedDisplayMode? {
        guard !ambiguousKeys.contains(identity.persistenceKey) else { return nil }
        return displays[identity.persistenceKey]?.mode
    }

    mutating func recordMode(
        _ mode: ModeDescriptor,
        for identity: DisplayIdentity,
        at date: Date = Date()
    ) {
        recordMode(SavedDisplayMode(mode: mode), for: identity, at: date)
    }

    mutating func recordMode(
        _ mode: SavedDisplayMode,
        for identity: DisplayIdentity,
        at date: Date = Date()
    ) {
        var record = displays[identity.persistenceKey]
            ?? SavedDisplayRecord(identity: identity, lastSeen: date)
        record.identity = identity
        record.mode = mode
        record.lastSeen = date
        displays[identity.persistenceKey] = record
    }

    mutating func recordOrigin(
        _ origin: DisplayOrigin?,
        for identity: DisplayIdentity,
        at date: Date = Date()
    ) {
        var record = displays[identity.persistenceKey]
            ?? SavedDisplayRecord(identity: identity, lastSeen: date)
        record.identity = identity
        record.origin = origin
        record.lastSeen = date
        displays[identity.persistenceKey] = record
    }

    func layout(for identities: [DisplayIdentity]) -> SavedLayout? {
        layouts[SavedLayout.key(for: identities.map(\.persistenceKey))]
    }

    mutating func recordLayout(
        for identities: [DisplayIdentity],
        origins: [String: DisplayOrigin],
        mainDisplayKey: String?,
        at date: Date = Date()
    ) -> SavedLayout? {
        guard !identities.isEmpty else { return nil }
        let layout = SavedLayout(
            displayKeys: identities.map(\.persistenceKey),
            origins: origins,
            mainDisplayKey: mainDisplayKey,
            lastSeen: date
        )
        layouts[layout.key] = layout
        return layout
    }
}

/// Atomic, schema-versioned JSON store for display memory.
///
/// Writes go to a temporary file in the same directory and are then replaced into
/// place, so a crash or full disk cannot leave a truncated `displays.json` behind.
public final class DisplayMemoryStore: @unchecked Sendable {
    public let fileURL: URL
    private let fileManager: FileManager
    private let lock = NSLock()
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(fileURL: URL = DisplayMemoryStore.defaultFileURL(), fileManager: FileManager = .default) {
        self.fileURL = fileURL
        self.fileManager = fileManager
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder
    }

    public static func defaultFileURL(
        fileManager: FileManager = .default,
        appName: String = "Nits"
    ) -> URL {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory())
                .appendingPathComponent("Library/Application Support", isDirectory: true)
        return base
            .appendingPathComponent(appName, isDirectory: true)
            .appendingPathComponent("displays.json", isDirectory: false)
    }

    public func load() throws -> DisplayMemoryDocument {
        lock.lock()
        defer { lock.unlock() }
        return try loadLocked()
    }

    public func save(_ document: DisplayMemoryDocument) throws {
        lock.lock()
        defer { lock.unlock() }
        try saveLocked(document)
    }

    /// Read-modify-write under one lock, so two concurrent saves cannot lose an update.
    @discardableResult
    public func update(
        _ transform: (inout DisplayMemoryDocument) -> Void
    ) throws -> DisplayMemoryDocument {
        lock.lock()
        defer { lock.unlock() }
        var document = try loadLocked()
        transform(&document)
        document.schemaVersion = DisplayMemoryDocument.currentSchemaVersion
        try saveLocked(document)
        return document
    }

    private func loadLocked() throws -> DisplayMemoryDocument {
        guard fileManager.fileExists(atPath: fileURL.path) else {
            return DisplayMemoryDocument()
        }
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch {
            throw LayoutStoreError.corruptStore(error.localizedDescription)
        }
        do {
            return try decoder.decode(DisplayMemoryDocument.self, from: data)
        } catch let error as LayoutStoreError {
            throw error
        } catch {
            throw LayoutStoreError.corruptStore(error.localizedDescription)
        }
    }

    private func saveLocked(_ document: DisplayMemoryDocument) throws {
        var document = document
        document.schemaVersion = DisplayMemoryDocument.currentSchemaVersion
        document.lastSaved = Date()

        let directory = fileURL.deletingLastPathComponent()
        let tempURL = directory.appendingPathComponent(
            ".displays-\(UUID().uuidString).json",
            isDirectory: false
        )
        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try encoder.encode(document)
            try data.write(to: tempURL, options: [])
            if fileManager.fileExists(atPath: fileURL.path) {
                _ = try fileManager.replaceItemAt(fileURL, withItemAt: tempURL)
            } else {
                try fileManager.moveItem(at: tempURL, to: fileURL)
            }
        } catch {
            try? fileManager.removeItem(at: tempURL)
            throw LayoutStoreError.writeFailed(error.localizedDescription)
        }
    }
}
