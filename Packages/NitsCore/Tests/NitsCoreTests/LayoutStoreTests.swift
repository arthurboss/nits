import Foundation
import Testing
@testable import NitsCore

@Suite("Layout store")
struct LayoutStoreTests {
    private func identity(
        serial: String = "ABC123",
        vendor: UInt32 = 0x10AC,
        model: UInt32 = 0xD066,
        name: String = "Test Display",
        isBuiltin: Bool = false
    ) -> DisplayIdentity {
        DisplayIdentity(
            vendor: vendor,
            model: model,
            serial: 0,
            serialString: serial,
            systemUUID: nil,
            unitNumber: 1,
            location: nil,
            name: name,
            isBuiltin: isBuiltin
        )
    }

    private func mode(hz: Double = 60) -> ModeDescriptor {
        ModeDescriptor(
            ioDisplayModeID: 12,
            width: 2560,
            height: 1440,
            pixelWidth: 5120,
            pixelHeight: 2880,
            refreshRate: hz
        )
    }

    private func makeStore() -> (DisplayMemoryStore, URL) {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("nits-layout-tests-\(UUID().uuidString)", isDirectory: true)
        let url = directory.appendingPathComponent("displays.json")
        return (DisplayMemoryStore(fileURL: url), directory)
    }

    @Test("A missing store loads an empty current-version document")
    func missingStoreIsEmpty() throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }

        let document = try store.load()
        #expect(document.schemaVersion == DisplayMemoryDocument.currentSchemaVersion)
        #expect(document.displays.isEmpty)
        #expect(document.layouts.isEmpty)
    }

    @Test("Modes and origins survive a save and load")
    func roundTrip() throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let display = identity()

        try store.update { document in
            document.recordMode(mode(hz: 143.97), for: display, at: Date(timeIntervalSince1970: 1_700_000_000))
            document.recordOrigin(DisplayOrigin(x: 0, y: 24), for: display, at: Date(timeIntervalSince1970: 1_700_000_000))
        }

        let loaded = try store.load()
        #expect(loaded.schemaVersion == DisplayMemoryDocument.currentSchemaVersion)
        let record = try #require(loaded.displays[display.persistenceKey])
        #expect(record.mode?.width == 2560)
        #expect(record.mode?.refreshRate == 143.97)
        #expect(record.mode?.ioDisplayModeID == 12)
        #expect(record.origin == DisplayOrigin(x: 0, y: 24))
        #expect(record.lastSeen == Date(timeIntervalSince1970: 1_700_000_000))
    }

    @Test("Saving writes no temporary files behind")
    func leavesNoTemporaryFiles() throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }

        try store.save(DisplayMemoryDocument())
        let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        #expect(names == ["displays.json"])
    }

    @Test("A schema 0 array migrates to the current schema")
    func migratesLegacyArray() throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let display = identity()

        let legacy = """
        {
          "displays": [
            {
              "identity": {
                "vendor": 4268,
                "model": 53350,
                "serial": 0,
                "serialString": "ABC123",
                "unitNumber": 1,
                "name": "Test Display",
                "isBuiltin": false
              },
              "mode": {"width": 2560, "height": 1440, "pixelWidth": 5120, "pixelHeight": 2880, "refreshRate": 60, "ioDisplayModeID": 12},
              "lastSeen": "2026-01-02T03:04:05Z"
            }
          ]
        }
        """
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(legacy.utf8).write(to: store.fileURL)

        let loaded = try store.load()
        #expect(loaded.schemaVersion == DisplayMemoryDocument.currentSchemaVersion)
        #expect(loaded.displays.count == 1)
        #expect(loaded.displays[display.persistenceKey]?.mode?.pixelWidth == 5120)

        try store.save(loaded)
        let rewritten = try String(contentsOf: store.fileURL, encoding: .utf8)
        #expect(rewritten.contains("\"schemaVersion\""))
        #expect(rewritten.contains("\"schemaVersion\" : 1"))
    }

    @Test("A newer schema is refused instead of guessed at")
    func refusesNewerSchema() throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(#"{"schemaVersion": 99, "displays": {}}"#.utf8).write(to: store.fileURL)

        do {
            _ = try store.load()
            Issue.record("expected an unsupported schema error")
        } catch let error as LayoutStoreError {
            #expect(error == .unsupportedSchemaVersion(99))
        } catch {
            Issue.record("unexpected error: \(error)")
        }
    }

    @Test("Corrupt JSON is reported and the file is kept")
    func corruptStoreIsKept() throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("{ not json".utf8).write(to: store.fileURL)

        do {
            _ = try store.load()
            Issue.record("expected a corrupt store error")
        } catch let error as LayoutStoreError {
            guard case .corruptStore = error else {
                Issue.record("unexpected error: \(error)")
                return
            }
        } catch {
            Issue.record("unexpected error: \(error)")
        }
        #expect(FileManager.default.fileExists(atPath: store.fileURL.path))
    }

    @Test("Ambiguous keys never return a saved mode")
    func ambiguityRefusesLookup() {
        var document = DisplayMemoryDocument()
        let display = identity()
        document.recordMode(mode(), for: display)

        #expect(document.savedMode(for: display) == SavedDisplayMode(mode: mode()))
        #expect(document.savedMode(for: display, ambiguousKeys: [display.persistenceKey]) == nil)
    }

    @Test("A layout key is order independent")
    func layoutKeyIsSorted() {
        let a = identity(serial: "A").persistenceKey
        let b = identity(serial: "B").persistenceKey
        #expect(SavedLayout.key(for: [a, b]) == SavedLayout.key(for: [b, a]))
        #expect(SavedLayout.key(for: [a]) != SavedLayout.key(for: [a, b]))
    }

    @Test("Layouts round-trip per display set")
    func layoutRoundTrip() throws {
        let first = identity(serial: "A")
        let second = identity(serial: "B", vendor: 0x1234)
        var document = DisplayMemoryDocument()

        let created = document.recordLayout(
            for: [first, second],
            origins: [
                first.persistenceKey: DisplayOrigin(x: 0, y: 0),
                second.persistenceKey: DisplayOrigin(x: 1920, y: 0),
            ],
            mainDisplayKey: first.persistenceKey
        )
        let layout = try #require(created)
        #expect(layout.displayKeys == [first.persistenceKey, second.persistenceKey].sorted())
        #expect(document.layout(for: [second, first])?.mainDisplayKey == first.persistenceKey)

        let encoded = try JSONEncoder().encode(document)
        let decoded = try JSONDecoder().decode(DisplayMemoryDocument.self, from: encoded)
        #expect(decoded.layout(for: [second, first])?.origins[second.persistenceKey] == DisplayOrigin(x: 1920, y: 0))
    }

    @Test("An update keeps records it did not touch")
    func updateIsReadModifyWrite() throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = identity(serial: "A")
        let second = identity(serial: "B")

        try store.update { $0.recordMode(mode(hz: 60), for: first) }
        try store.update { $0.recordMode(mode(hz: 120), for: second) }

        let loaded = try store.load()
        #expect(loaded.displays[first.persistenceKey]?.mode?.refreshRate == 60)
        #expect(loaded.displays[second.persistenceKey]?.mode?.refreshRate == 120)
    }
}
