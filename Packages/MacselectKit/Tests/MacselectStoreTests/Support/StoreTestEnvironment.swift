import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport

@testable import MacselectStore

/// An in-memory file system plus the paths of a fake installation, shared by the store tests.
struct StoreTestEnvironment {
    static let fixedNow = Date(timeIntervalSince1970: 1_796_000_000)

    let paths = AppPaths(
        root: URL(filePath: "/AppData/macselect", directoryHint: .isDirectory),
        userHome: URL(filePath: "/Users/tester", directoryHint: .isDirectory),
        temporaryRoot: URL(filePath: "/Temp/macselect", directoryHint: .isDirectory))
    let fileSystem = RecordingFileSystem()

    func collectionStore(migrationSteps: [Int: SchemaMigration.Step] = SchemaMigration.steps) -> FileCollectionStore {
        FileCollectionStore(
            paths: paths, reader: fileSystem, writer: fileSystem, now: { Self.fixedNow },
            migrationSteps: migrationSteps)
    }

    func settingsStore() -> FileSettingsStore {
        FileSettingsStore(paths: paths, reader: fileSystem, writer: fileSystem, now: { Self.fixedNow })
    }

    func historyStore(maximumFileSize: Int64 = 1024 * 1024, archivedGenerations: Int = 2) -> FileHistoryStore {
        FileHistoryStore(
            paths: paths, reader: fileSystem, writer: fileSystem, maximumFileSize: maximumFileSize,
            archivedGenerations: archivedGenerations)
    }

    /// Puts a raw file into the collections folder.
    func addCollectionFile(_ name: String, json: String) async {
        await fileSystem.memory.addFile(
            paths.collectionsDirectory.appending(path: name).path(), contents: Data(json.utf8))
    }

    func paths(below url: URL) async -> [String] {
        await fileSystem.memory.allPaths(below: url.path(percentEncoded: false))
    }

    func text(at url: URL) async -> String? {
        await fileSystem.memory.contents(of: url.path(percentEncoded: false)).map {
            String(decoding: $0, as: UTF8.self)
        }
    }

    static func record(
        _ collection: CollectionID, startedAt offset: TimeInterval, outcome: RunOutcome = .succeeded
    ) -> RunRecord {
        let start = fixedNow.addingTimeInterval(offset)
        return RunRecord(
            id: RunID(), collectionID: collection, trigger: .schedule, startedAt: start,
            finishedAt: start.addingTimeInterval(42), outcome: outcome, fileCount: 3, totalBytes: 1_024,
            destinations: [], issues: [], password: PasswordStamp(ref: .default, version: 1))
    }
}

/// Forwards to `InMemoryFileSystem` and records the permission flags the store asks for.
actor RecordingFileSystem: FileSystemReading, FileWriting {
    let memory = InMemoryFileSystem()
    private(set) var ownerOnlyFlags: [String: Bool] = [:]

    // MARK: FileSystemReading

    func item(at url: URL) async throws(MacselectError) -> FileItem { try await memory.item(at: url) }

    func contentsOfDirectory(at url: URL, includeHidden: Bool) async throws(MacselectError) -> [FileItem] {
        try await memory.contentsOfDirectory(at: url, includeHidden: includeHidden)
    }

    func subtree(at url: URL, excluding patterns: [ExcludePattern]) async throws(MacselectError) -> [FileItem] {
        try await memory.subtree(at: url, excluding: patterns)
    }

    func itemExists(at url: URL) async -> Bool { await memory.itemExists(at: url) }

    // MARK: FileWriting

    func createDirectory(at url: URL, ownerOnly: Bool) async throws(MacselectError) {
        ownerOnlyFlags[Self.key(url)] = ownerOnly
        try await memory.createDirectory(at: url, ownerOnly: ownerOnly)
    }

    func write(_ data: Data, to url: URL, ownerOnly: Bool) async throws(MacselectError) {
        ownerOnlyFlags[Self.key(url)] = ownerOnly
        try await memory.write(data, to: url, ownerOnly: ownerOnly)
    }

    func readData(at url: URL) async throws(MacselectError) -> Data { try await memory.readData(at: url) }

    func appendLine(_ line: Data, to url: URL) async throws(MacselectError) {
        try await memory.appendLine(line, to: url)
    }

    func moveItem(from source: URL, to destination: URL) async throws(MacselectError) {
        try await memory.moveItem(from: source, to: destination)
    }

    func removeItem(at url: URL) async throws(MacselectError) { try await memory.removeItem(at: url) }

    func setExtendedAttribute(_ name: String, value: Data, at url: URL) async throws(MacselectError) {
        try await memory.setExtendedAttribute(name, value: value, at: url)
    }

    func extendedAttribute(_ name: String, at url: URL) async throws(MacselectError) -> Data? {
        try await memory.extendedAttribute(name, at: url)
    }

    /// The flag of the last write or folder creation at `url`; `nil` when it never happened.
    func ownerOnly(at url: URL) -> Bool? {
        ownerOnlyFlags[Self.key(url)]
    }

    private static func key(_ url: URL) -> String {
        (url.path(percentEncoded: false) as NSString).standardizingPath
    }
}
