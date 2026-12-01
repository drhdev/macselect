import Foundation
import MacselectModel
import MacselectPorts

/// Stores the app settings in `settings.json` under `AppPaths` (never `UserDefaults`).
///
/// - A missing file yields the defaults.
/// - A damaged file is moved to quarantine and reported once with `collectionFileCorrupt("settings.json")`;
///   the next load returns the defaults.
/// - A file from a newer macselect is reported with `unsupportedSchemaVersion` and is never overwritten.
public actor FileSettingsStore: SettingsStoring {
    private let paths: AppPaths
    private let reader: any FileSystemReading
    private let writer: any FileWriting
    private let keeper: DamagedFileKeeper
    /// Set when the file on disk is newer than this build; saving would lose its data.
    private var newerVersionOnDisk: Int?

    /// Creates the store.
    /// - Parameters:
    ///   - paths: the app's folders.
    ///   - reader: read access to the file system.
    ///   - writer: write access to the file system.
    ///   - now: time source for quarantine names.
    public init(
        paths: AppPaths, reader: any FileSystemReading, writer: any FileWriting,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.paths = paths
        self.reader = reader
        self.writer = writer
        self.keeper = DamagedFileKeeper(paths: paths, reader: reader, writer: writer, now: now)
    }

    // MARK: SettingsStoring

    public func load() async throws(MacselectError) -> AppSettings {
        let url = paths.settingsFile
        guard await reader.itemExists(at: url) else {
            newerVersionOnDisk = nil
            return AppSettings()
        }
        let data = try await writer.readData(at: url)
        let version = SchemaMigration.schemaVersion(of: data)
        if let version, version > AppSettings.currentSchemaVersion {
            newerVersionOnDisk = version
            throw .unsupportedSchemaVersion(version)
        }
        newerVersionOnDisk = nil
        do {
            return try StoreCoding.decoder().decode(AppSettings.self, from: data)
        } catch {
            StoreLog.logger.error("settings.json can't be decoded: \(String(describing: error), privacy: .private)")
            try await keeper.quarantine(url)
            throw .collectionFileCorrupt(fileName: url.lastPathComponent)
        }
    }

    /// Writes `settings.json` atomically and owner-only.
    /// - Throws: `unsupportedSchemaVersion` when the last load found a file from a newer macselect.
    public func save(_ settings: AppSettings) async throws(MacselectError) {
        if let newerVersionOnDisk { throw .unsupportedSchemaVersion(newerVersionOnDisk) }
        let url = paths.settingsFile
        try await writer.createDirectory(at: paths.root, ownerOnly: true)
        let data = try StoreCoding.encode(settings, with: StoreCoding.documentEncoder(), for: url)
        try await writer.write(data, to: url, ownerOnly: true)
    }
}
