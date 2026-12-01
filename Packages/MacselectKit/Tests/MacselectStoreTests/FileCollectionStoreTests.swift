import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectStore

@Suite("FileCollectionStore")
struct FileCollectionStoreTests {
    let environment = StoreTestEnvironment()

    // MARK: Save and load

    @Test func savedCollectionsLoadAgainSortedByName() async throws {
        let store = environment.collectionStore()
        try await store.save(SampleCollections.enpass)
        try await store.save(SampleCollections.dotfiles)

        let result = await environment.collectionStore().loadAll()

        #expect(result.failures.isEmpty)
        #expect(result.collections == [SampleCollections.dotfiles, SampleCollections.enpass])
    }

    @Test func saveWritesOneOwnerOnlyFilePerCollection() async throws {
        let store = environment.collectionStore()
        try await store.save(SampleCollections.enpass)

        let file = environment.paths.collectionFile(for: SampleCollections.enpass.id)
        #expect(await environment.paths(below: environment.paths.collectionsDirectory) == [file.path()])
        #expect(await environment.fileSystem.ownerOnly(at: file) == true)
        #expect(await environment.fileSystem.ownerOnly(at: environment.paths.collectionsDirectory) == true)
        #expect(await environment.fileSystem.ownerOnly(at: environment.paths.root) == true)
    }

    @Test func savedFileIsReadableVersionedJSON() async throws {
        try await environment.collectionStore().save(SampleCollections.enpass)

        let text = try #require(
            await environment.text(at: environment.paths.collectionFile(for: SampleCollections.enpass.id)))
        #expect(text.contains("\"schemaVersion\" : 1"))
        #expect(text.contains("\"path\" : \"~/Documents/Enpass/Backups\""))
    }

    @Test func absoluteHomePathsAreStoredWithTilde() async throws {
        let collection = BackupCollection(
            name: "Absolute",
            tree: [.item(ItemNode(source: SourceRef(path: "/Users/tester/Documents/a.txt")))],
            destinations: [Destination(kind: .localFolder(SourceRef(path: "/Users/tester/Backups")))],
            lastSourceLocation: SourceRef(path: "/Users/tester/Desktop"))
        try await environment.collectionStore().save(collection)

        let text = try #require(await environment.text(at: environment.paths.collectionFile(for: collection.id)))
        #expect(!text.contains("/Users/tester"))

        let loaded = try #require(await environment.collectionStore().loadAll().collections.first)
        guard case .item(let item) = loaded.tree.first, case .localFolder(let folder) = loaded.destinations.first?.kind
        else {
            Issue.record("unexpected structure")
            return
        }
        #expect(item.source.path == "~/Documents/a.txt")
        #expect(folder.path == "~/Backups")
        #expect(loaded.lastSourceLocation?.path == "~/Desktop")
        #expect(item.source.resolvedURL(home: environment.paths.userHome).path() == "/Users/tester/Documents/a.txt")
    }

    @Test func pathsOutsideTheHomeStayAbsolute() async throws {
        let collection = BackupCollection(
            name: "System", tree: [.item(ItemNode(source: SourceRef(path: "/etc/hosts")))])
        try await environment.collectionStore().save(collection)

        let loaded = try #require(await environment.collectionStore().loadAll().collections.first)
        #expect(loaded == collection)
    }

    @Test func bookmarksSurviveInTheLibrary() async throws {
        let bookmark = Data([1, 2, 3])
        let collection = BackupCollection(
            name: "Bookmarked", tree: [.item(ItemNode(source: SourceRef(path: "~/.zshrc", bookmark: bookmark)))])
        try await environment.collectionStore().save(collection)

        let loaded = try #require(await environment.collectionStore().loadAll().collections.first)
        #expect(loaded == collection)
    }

    @Test func loadWithoutFolderIsEmpty() async {
        let result = await environment.collectionStore().loadAll()
        #expect(result.collections.isEmpty)
        #expect(result.failures.isEmpty)
    }

    @Test func otherFilesInTheFolderAreIgnored() async throws {
        try await environment.collectionStore().save(SampleCollections.enpass)
        await environment.addCollectionFile("Notes.txt", json: "hello")
        await environment.addCollectionFile("old.v0.bak", json: "{}")

        let result = await environment.collectionStore().loadAll()
        #expect(result.collections == [SampleCollections.enpass])
        #expect(result.failures.isEmpty)
    }

    @Test func saveReportsWriteFailures() async {
        let file = environment.paths.collectionFile(for: SampleCollections.enpass.id)
        await environment.fileSystem.memory.failOperations(at: file.path())

        await #expect(throws: MacselectError.writeFailed(path: file.path(), detail: "injected failure")) {
            try await environment.collectionStore().save(SampleCollections.enpass)
        }
    }

    // MARK: Delete

    @Test func deleteRemovesTheFile() async throws {
        let store = environment.collectionStore()
        try await store.save(SampleCollections.enpass)
        try await store.save(SampleCollections.dotfiles)

        try await store.delete(SampleCollections.enpass.id)

        #expect(await store.loadAll().collections == [SampleCollections.dotfiles])
    }

    @Test func deletingAMissingCollectionIsNoError() async throws {
        try await environment.collectionStore().delete(CollectionID())
    }

    // MARK: Damaged and newer files

    @Test func damagedFileIsQuarantinedAndOthersStillLoad() async throws {
        let store = environment.collectionStore()
        try await store.save(SampleCollections.enpass)
        let damaged = "{ \"schemaVersion\": 1, \"name\": "
        await environment.addCollectionFile("Broken.json", json: damaged)

        let result = await store.loadAll()

        #expect(result.collections == [SampleCollections.enpass])
        #expect(result.failures == [.collectionFileCorrupt(fileName: "Broken.json")])
        let quarantined = await environment.paths(below: environment.paths.quarantineDirectory)
        #expect(quarantined == [environment.paths.quarantineDirectory.path() + "Broken-20261130T005320Z.json"])
        #expect(await environment.text(at: URL(filePath: try #require(quarantined.first))) == damaged)
        #expect(
            await environment.paths(below: environment.paths.collectionsDirectory) == [
                environment.paths.collectionFile(for: SampleCollections.enpass.id).path()
            ])
    }

    @Test func repeatedDamageNeverOverwritesEarlierCopies() async throws {
        let store = environment.collectionStore()
        await environment.addCollectionFile("Broken.json", json: "first")
        _ = await store.loadAll()
        await environment.addCollectionFile("Broken.json", json: "second")
        _ = await store.loadAll()

        let quarantined = await environment.paths(below: environment.paths.quarantineDirectory)
        #expect(quarantined.count == 2)
        let contents = await quarantined.asyncMap { await environment.text(at: URL(filePath: $0)) }
        #expect(Set(contents.compactMap(\.self)) == ["first", "second"])
    }

    @Test func fileWithMissingRequiredFieldsIsDamaged() async {
        await environment.addCollectionFile("NoName.json", json: #"{"schemaVersion": 1, "id": "\#(UUID())"}"#)

        let result = await environment.collectionStore().loadAll()
        #expect(result.failures == [.collectionFileCorrupt(fileName: "NoName.json")])
    }

    @Test func newerSchemaIsReportedAndLeftUntouched() async {
        let json = #"{"schemaVersion": 2, "id": "\#(UUID())", "name": "Future"}"#
        await environment.addCollectionFile("Future.json", json: json)

        let result = await environment.collectionStore().loadAll()

        #expect(result.collections.isEmpty)
        #expect(result.failures == [.unsupportedSchemaVersion(2)])
        let file = environment.paths.collectionsDirectory.appending(path: "Future.json")
        #expect(await environment.text(at: file) == json)
        #expect(await environment.paths(below: environment.paths.quarantineDirectory).isEmpty)
    }
}

extension Array {
    fileprivate func asyncMap<Mapped>(_ transform: (Element) async -> Mapped) async -> [Mapped] {
        var result: [Mapped] = []
        for element in self { result.append(await transform(element)) }
        return result
    }
}
