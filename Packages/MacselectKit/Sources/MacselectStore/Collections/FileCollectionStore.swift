import Foundation
import MacselectModel
import MacselectPorts

/// Stores each collection as one readable JSON file `Collections/<id>.json` under `AppPaths`.
///
/// - Writes are atomic and owner-only (`0600`, folders `0700`).
/// - Paths in the home directory are stored as `~/…`.
/// - Damaged files are moved to `AppPaths.quarantineDirectory` and reported, never overwritten.
/// - Older schema versions are migrated on load; the original is kept as `<name>.v<n>.bak`.
/// - Files without identifiers, with another file name or with a duplicate ID are normalized on load
///   and rewritten under their canonical name.
///
/// All file access goes through the `FileSystemReading` and `FileWriting` ports (decision E8).
public actor FileCollectionStore: CollectionStoring {
    private struct Candidate {
        var url: URL
        var data: Data
        var decoded: CollectionFileCodec.Decoded
    }

    private let paths: AppPaths
    private let reader: any FileSystemReading
    private let writer: any FileWriting
    private let codec: CollectionFileCodec
    private let keeper: DamagedFileKeeper

    /// Creates the store.
    /// - Parameters:
    ///   - paths: the app's folders; nothing outside them is touched except explicit export and import URLs.
    ///   - reader: read access to the file system.
    ///   - writer: write access to the file system.
    ///   - now: time source for quarantine names.
    public init(
        paths: AppPaths, reader: any FileSystemReading, writer: any FileWriting,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.init(paths: paths, reader: reader, writer: writer, now: now, migrationSteps: SchemaMigration.steps)
    }

    /// Creates the store with custom migration steps; for tests of the migration path.
    init(
        paths: AppPaths, reader: any FileSystemReading, writer: any FileWriting,
        now: @escaping @Sendable () -> Date, migrationSteps: [Int: SchemaMigration.Step]
    ) {
        self.paths = paths
        self.reader = reader
        self.writer = writer
        self.codec = CollectionFileCodec(home: paths.userHome, migrationSteps: migrationSteps)
        self.keeper = DamagedFileKeeper(paths: paths, reader: reader, writer: writer, now: now)
    }

    // MARK: CollectionStoring

    /// Loads every `*.json` file in the collections folder, sorted by name.
    /// Problems with single files are reported in `failures`; the other collections still load.
    public func loadAll() async -> CollectionLoadResult {
        let directory = paths.collectionsDirectory
        guard await reader.itemExists(at: directory) else { return CollectionLoadResult(collections: []) }

        let files: [FileItem]
        do {
            files = try await reader.contentsOfDirectory(at: directory, includeHidden: false)
                .filter { !$0.isDirectory && $0.url.pathExtension.lowercased() == "json" }
                .sorted { $0.name < $1.name }
        } catch {
            return CollectionLoadResult(collections: [], failures: [error])
        }

        var failures: [MacselectError] = []
        var candidates: [Candidate] = []
        for file in files {
            do {
                candidates.append(try await readCandidate(file.url))
            } catch {
                failures.append(error)
            }
        }

        let collections = await normalize(candidates)
        return CollectionLoadResult(
            collections: collections.sorted { lhs, rhs in
                let order = lhs.name.localizedStandardCompare(rhs.name)
                return order == .orderedSame ? lhs.id.description < rhs.id.description : order == .orderedAscending
            },
            failures: failures)
    }

    /// Writes the collection atomically to `Collections/<id>.json`.
    public func save(_ collection: BackupCollection) async throws(MacselectError) {
        try await ensureDirectories()
        let url = paths.collectionFile(for: collection.id)
        try await writer.write(codec.encodeForLibrary(collection, url: url), to: url, ownerOnly: true)
    }

    /// Removes the collection file. A missing file is not an error. The history stays until
    /// `HistoryStoring.deleteHistory(for:)` is called.
    public func delete(_ id: CollectionID) async throws(MacselectError) {
        try await writer.removeItem(at: paths.collectionFile(for: id))
    }

    /// Writes a `.macselect` file at a location the user chose, without bookmark data.
    public func export(_ collection: BackupCollection, to url: URL) async throws(MacselectError) {
        try await writer.write(codec.encodeForExport(collection, url: url), to: url, ownerOnly: true)
    }

    /// Reads a `.macselect` file, migrates it and saves it to the library.
    /// When a collection with the same ID already exists, the import gets a new ID.
    /// The imported file itself is never changed, even when it is damaged.
    public func importCollection(from url: URL) async throws(MacselectError) -> BackupCollection {
        let data = try await writer.readData(at: url)
        var collection = try codec.decode(data, fileName: url.lastPathComponent).collection
        if await reader.itemExists(at: paths.collectionFile(for: collection.id)) {
            collection.id = CollectionID()
        }
        try await save(collection)
        return collection
    }

    // MARK: Loading

    private func readCandidate(_ url: URL) async throws(MacselectError) -> Candidate {
        let data = try await writer.readData(at: url)
        do {
            return Candidate(url: url, data: data, decoded: try codec.decode(data, fileName: url.lastPathComponent))
        } catch .unsupportedSchemaVersion(let version) {
            // Not damaged, only newer: leave the file untouched for the newer macselect.
            throw .unsupportedSchemaVersion(version)
        } catch {
            do {
                try await keeper.quarantine(url)
            } catch let quarantineError {
                StoreLog.logger.error("Quarantine failed: \(String(describing: quarantineError), privacy: .private)")
            }
            throw error
        }
    }

    /// Resolves duplicate IDs (files already named after their ID win) and rewrites files that
    /// were migrated, got new identifiers or carry a non-canonical name.
    private func normalize(_ candidates: [Candidate]) async -> [BackupCollection] {
        let ordered = candidates.sorted { lhs, rhs in
            let lhsCanonical = isCanonical(lhs), rhsCanonical = isCanonical(rhs)
            return lhsCanonical == rhsCanonical ? lhs.url.lastPathComponent < rhs.url.lastPathComponent : lhsCanonical
        }
        var seen: Set<CollectionID> = []
        var result: [BackupCollection] = []
        for var candidate in ordered {
            var needsRewrite = candidate.decoded.wasMigrated || candidate.decoded.assignedIdentifiers
            if seen.contains(candidate.decoded.collection.id) {
                candidate.decoded.collection.id = CollectionID()
                needsRewrite = true
            }
            seen.insert(candidate.decoded.collection.id)
            if !isCanonical(candidate) { needsRewrite = true }
            if needsRewrite { await rewrite(candidate) }
            result.append(candidate.decoded.collection)
        }
        return result
    }

    private func rewrite(_ candidate: Candidate) async {
        let collection = candidate.decoded.collection
        let target = paths.collectionFile(for: collection.id)
        do {
            if candidate.decoded.wasMigrated {
                try await keeper.keepBackup(
                    of: candidate.data, for: candidate.url, version: candidate.decoded.originalVersion)
            }
            try await save(collection)
            if candidate.url.standardizedFileURL != target.standardizedFileURL {
                try await writer.removeItem(at: candidate.url)
            }
        } catch {
            // The collection is loaded anyway; the next successful save writes the normalized form.
            StoreLog.logger.error(
                "Couldn't normalize \(candidate.url.lastPathComponent, privacy: .private): \(String(describing: error), privacy: .private)"
            )
        }
    }

    private func isCanonical(_ candidate: Candidate) -> Bool {
        candidate.url.lastPathComponent == paths.collectionFile(for: candidate.decoded.collection.id).lastPathComponent
    }

    private func ensureDirectories() async throws(MacselectError) {
        try await writer.createDirectory(at: paths.root, ownerOnly: true)
        try await writer.createDirectory(at: paths.collectionsDirectory, ownerOnly: true)
    }
}
