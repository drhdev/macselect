import Foundation
import MacselectModel

/// Reads and writes the JSON form of a collection: schema migration, decoding and the `~` placeholder.
struct CollectionFileCodec: Sendable {
    /// Result of decoding one collection file.
    struct Decoded: Sendable {
        var collection: BackupCollection
        /// Schema version found in the file before migration.
        var originalVersion: Int
        /// `true` when nodes or destinations had no `id` and got a new one (decision E7).
        var assignedIdentifiers: Bool

        var wasMigrated: Bool { originalVersion < BackupCollection.currentSchemaVersion }
    }

    /// Migration steps indexed by their source version; the model's steps by default.
    let migrationSteps: [Int: SchemaMigration.Step]
    /// Home directory used for the `~` placeholder.
    let home: URL

    init(home: URL, migrationSteps: [Int: SchemaMigration.Step] = SchemaMigration.steps) {
        self.home = home
        self.migrationSteps = migrationSteps
    }

    // MARK: Decoding

    /// Migrates and decodes a collection file.
    /// - Parameters:
    ///   - data: the raw file content.
    ///   - fileName: used in error messages.
    /// - Returns: the current-version collection and what had to be changed while reading it.
    /// - Throws: `unsupportedSchemaVersion` for files from a newer macselect, `collectionFileCorrupt` otherwise.
    func decode(_ data: Data, fileName: String) throws(MacselectError) -> Decoded {
        guard let version = SchemaMigration.schemaVersion(of: data) else {
            throw .collectionFileCorrupt(fileName: fileName)
        }
        guard version <= BackupCollection.currentSchemaVersion else {
            throw .unsupportedSchemaVersion(version)
        }
        let migrated = try migrate(data, from: version, fileName: fileName)
        let decoder = StoreCoding.decoder()
        do {
            let collection = try decoder.decode(BackupCollection.self, from: migrated)
            // Missing identifiers are generated randomly while decoding, so a second decode
            // differs exactly when the file lacked some of them.
            let again = try decoder.decode(BackupCollection.self, from: migrated)
            return Decoded(collection: collection, originalVersion: version, assignedIdentifiers: collection != again)
        } catch {
            StoreLog.logger.error(
                "Collection file \(fileName, privacy: .private) can't be decoded: \(String(describing: error), privacy: .private)"
            )
            throw .collectionFileCorrupt(fileName: fileName)
        }
    }

    /// Lifts the raw JSON object step by step to the current schema version.
    private func migrate(_ data: Data, from version: Int, fileName: String) throws(MacselectError) -> Data {
        guard version < BackupCollection.currentSchemaVersion else { return data }
        do {
            guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw MacselectError.collectionFileCorrupt(fileName: fileName)
            }
            var current = version
            while current < BackupCollection.currentSchemaVersion, let step = migrationSteps[current] {
                object = step(object)
                current += 1
                object["schemaVersion"] = current
            }
            object["schemaVersion"] = BackupCollection.currentSchemaVersion
            return try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        } catch {
            throw .collectionFileCorrupt(fileName: fileName)
        }
    }

    // MARK: Encoding

    /// Encodes a collection for the app library, with home paths abbreviated to `~`.
    func encodeForLibrary(_ collection: BackupCollection, url: URL) throws(MacselectError) -> Data {
        try StoreCoding.encode(
            collection.mappingSourceReferences { abbreviate($0) }, with: StoreCoding.documentEncoder(), for: url)
    }

    /// Encodes a collection for a `.macselect` export: `~` placeholders and no bookmark data,
    /// because bookmarks only work on this Mac.
    func encodeForExport(_ collection: BackupCollection, url: URL) throws(MacselectError) -> Data {
        let portable = collection.mappingSourceReferences { reference in
            var reference = abbreviate(reference)
            reference.bookmark = nil
            return reference
        }
        return try StoreCoding.encode(portable, with: StoreCoding.documentEncoder(), for: url)
    }

    private func abbreviate(_ reference: SourceRef) -> SourceRef {
        var reference = reference
        reference.path = HomeDirectoryPath.abbreviate(reference.path, home: home.path(percentEncoded: false))
        return reference
    }
}
