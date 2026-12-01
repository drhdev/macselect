import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectStore

@Suite("Collection normalization, migration, export and import")
struct CollectionNormalizationTests {
    let environment = StoreTestEnvironment()

    /// A handwritten file in the style of concept §8: no node or destination IDs.
    static let handwritten = """
        {
          "schemaVersion": 1,
          "id": "6F1C0000-0000-0000-0000-000000000001",
          "name": "Passwords & Keys",
          "layout": { "rootDrop": "flat" },
          "tree": [
            { "kind": "folder", "name": "Keys", "children": [
              { "kind": "item", "source": { "path": "~/.ssh" }, "exclude": ["known_hosts.old"] }
            ]},
            { "kind": "rule", "label": "Enpass Export",
              "source": { "folder": "~/Documents/Enpass Exports" },
              "patterns": ["*.json"], "select": { "newest": 1 } }
          ],
          "destinations": [
            { "type": "removableVolume", "volumeUUID": "A1B2", "subfolder": "macselect",
              "retention": { "keepLast": 1 }, "ejectAfterRun": true }
          ]
        }
        """
    static let handwrittenID = CollectionID(string: "6F1C0000-0000-0000-0000-000000000001")

    // MARK: Missing identifiers and file names (E7)

    @Test func missingIdentifiersAreAssignedOnceAndPersisted() async throws {
        await environment.addCollectionFile("Passwords.json", json: Self.handwritten)

        let first = try #require(await environment.collectionStore().loadAll().collections.first)
        let second = try #require(await environment.collectionStore().loadAll().collections.first)

        #expect(first.id == Self.handwrittenID)
        #expect(first == second)
        #expect(
            await environment.paths(below: environment.paths.collectionsDirectory) == [
                environment.paths.collectionFile(for: first.id).path()
            ])
    }

    @Test func duplicateIdentifierGetsANewOneAndTheCanonicalFileWins() async throws {
        let store = environment.collectionStore()
        try await store.save(SampleCollections.enpass)
        var copy = SampleCollections.enpass
        copy.name = "Copy"
        let encoded = try StoreCoding.documentEncoder().encode(copy)
        await environment.addCollectionFile("A-copy.json", json: String(decoding: encoded, as: UTF8.self))

        let collections = await store.loadAll().collections

        #expect(collections.count == 2)
        let original = try #require(collections.first { $0.name == "Enpass" })
        let duplicate = try #require(collections.first { $0.name == "Copy" })
        #expect(original == SampleCollections.enpass)
        #expect(duplicate.id != SampleCollections.enpass.id)
        #expect(await store.loadAll().collections.count == 2)
    }

    // MARK: Schema migration

    @Test func olderSchemaIsMigratedAndTheOriginalKept() async throws {
        let id = CollectionID()
        let original = #"{"schemaVersion": 0, "id": "\#(id)", "title": "Old style"}"#
        await environment.addCollectionFile("\(id).json", json: original)
        let renameTitle: SchemaMigration.Step = { object in
            var object = object
            object["name"] = object.removeValue(forKey: "title")
            return object
        }

        let store = environment.collectionStore(migrationSteps: [0: renameTitle])
        let collection = try #require(await store.loadAll().collections.first)

        #expect(collection.name == "Old style")
        #expect(collection.schemaVersion == BackupCollection.currentSchemaVersion)
        let backup = environment.paths.collectionsDirectory.appending(path: "\(id).v0.bak")
        #expect(await environment.text(at: backup) == original)
        let rewritten = try #require(await environment.text(at: environment.paths.collectionFile(for: id)))
        #expect(rewritten.contains("\"schemaVersion\" : 1"))
        // The rewritten file loads without migration steps.
        #expect(await environment.collectionStore().loadAll().collections == [collection])
    }

    @Test func codecRejectsInvalidJSONAsDamaged() {
        let codec = CollectionFileCodec(home: environment.paths.userHome)
        #expect(throws: MacselectError.collectionFileCorrupt(fileName: "x.json")) {
            try codec.decode(Data("[1, 2]".utf8), fileName: "x.json")
        }
        #expect(throws: MacselectError.collectionFileCorrupt(fileName: "x.json")) {
            try codec.decode(Data(), fileName: "x.json")
        }
    }

    // MARK: Export and import

    @Test func exportUsesTildeAndDropsBookmarks() async throws {
        let collection = BackupCollection(
            name: "Export",
            tree: [.item(ItemNode(source: SourceRef(path: "/Users/tester/.ssh", bookmark: Data([9, 9]))))],
            lastSourceLocation: SourceRef(path: "~/Desktop", bookmark: Data([7])))
        let url = URL(filePath: "/Exports/Export.macselect")

        try await environment.collectionStore().export(collection, to: url)

        let text = try #require(await environment.text(at: url))
        #expect(text.contains("\"path\" : \"~/.ssh\""))
        #expect(!text.contains("bookmark"))
        #expect(await environment.fileSystem.ownerOnly(at: url) == true)
    }

    @Test func importKeepsTheIDWhenItIsNewAndSavesIt() async throws {
        let url = URL(filePath: "/Exports/Enpass.macselect")
        try await environment.collectionStore().export(SampleCollections.enpass, to: url)

        let imported = try await environment.collectionStore().importCollection(from: url)

        #expect(imported == SampleCollections.enpass)
        #expect(await environment.collectionStore().loadAll().collections == [imported])
    }

    @Test func importAssignsANewIDWhenTheCollectionExists() async throws {
        let store = environment.collectionStore()
        try await store.save(SampleCollections.enpass)
        let url = URL(filePath: "/Exports/Enpass.macselect")
        try await store.export(SampleCollections.enpass, to: url)

        let imported = try await store.importCollection(from: url)

        #expect(imported.id != SampleCollections.enpass.id)
        #expect(imported.name == SampleCollections.enpass.name)
        #expect(await store.loadAll().collections.count == 2)
    }

    @Test func importOfAHandwrittenFileWorks() async throws {
        let url = URL(filePath: "/Exports/Hand.macselect")
        await environment.fileSystem.memory.addFile(url.path(), contents: Data(Self.handwritten.utf8))

        let imported = try await environment.collectionStore().importCollection(from: url)

        #expect(imported.name == "Passwords & Keys")
        #expect(imported.tree.count == 2)
    }

    @Test func damagedImportThrowsAndLeavesTheFileAlone() async {
        let url = URL(filePath: "/Exports/Broken.macselect")
        await environment.fileSystem.memory.addFile(url.path(), contents: Data("nope".utf8))

        await #expect(throws: MacselectError.collectionFileCorrupt(fileName: "Broken.macselect")) {
            try await environment.collectionStore().importCollection(from: url)
        }
        #expect(await environment.text(at: url) == "nope")
        #expect(await environment.paths(below: environment.paths.root).isEmpty)
    }

    @Test func importFromANewerVersionIsRefused() async {
        let url = URL(filePath: "/Exports/Future.macselect")
        let json = #"{"schemaVersion": 7, "id": "\#(UUID())", "name": "Future"}"#
        await environment.fileSystem.memory.addFile(url.path(), contents: Data(json.utf8))

        await #expect(throws: MacselectError.unsupportedSchemaVersion(7)) {
            try await environment.collectionStore().importCollection(from: url)
        }
    }

    @Test func importOfAMissingFileFails() async {
        await #expect(throws: MacselectError.self) {
            try await environment.collectionStore().importCollection(from: URL(filePath: "/nowhere.macselect"))
        }
    }
}
