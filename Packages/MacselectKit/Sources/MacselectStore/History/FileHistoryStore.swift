import Foundation
import MacselectModel
import MacselectPorts

/// Stores the run history as JSON Lines, one file per collection: `History/<id>.jsonl`.
///
/// When the current file would grow beyond `maximumFileSize`, it is rotated to `<id>.1.jsonl`
/// (older generations move up to `<id>.<n>.jsonl`, the oldest is dropped). So the history never
/// grows without bound and every read touches only small files.
/// Damaged lines, for example a line cut off by a crash, are skipped instead of failing the whole history.
public actor FileHistoryStore: HistoryStoring {
    /// Default size limit of one history file.
    public static let defaultMaximumFileSize: Int64 = 256 * 1024
    /// Default number of rotated files kept besides the current one.
    public static let defaultArchivedGenerations = 2

    private let paths: AppPaths
    private let reader: any FileSystemReading
    private let writer: any FileWriting
    private let maximumFileSize: Int64
    private let archivedGenerations: Int

    /// Creates the store.
    /// - Parameters:
    ///   - paths: the app's folders.
    ///   - reader: read access to the file system.
    ///   - writer: write access to the file system.
    ///   - maximumFileSize: size in bytes at which the current file is rotated.
    ///   - archivedGenerations: how many rotated files are kept; `0` drops old records on rotation.
    public init(
        paths: AppPaths, reader: any FileSystemReading, writer: any FileWriting,
        maximumFileSize: Int64 = FileHistoryStore.defaultMaximumFileSize,
        archivedGenerations: Int = FileHistoryStore.defaultArchivedGenerations
    ) {
        self.paths = paths
        self.reader = reader
        self.writer = writer
        self.maximumFileSize = max(1, maximumFileSize)
        self.archivedGenerations = max(0, archivedGenerations)
    }

    // MARK: HistoryStoring

    /// Appends one record as a single line, rotating first when the file would become too large.
    public func append(_ record: RunRecord) async throws(MacselectError) {
        let url = paths.historyFile(for: record.collectionID)
        let line = try StoreCoding.encode(record, with: StoreCoding.lineEncoder(), for: url)
        try await writer.createDirectory(at: paths.root, ownerOnly: true)
        try await writer.createDirectory(at: paths.historyDirectory, ownerOnly: true)

        if await reader.itemExists(at: url) {
            let size = try await reader.item(at: url).size
            if size > 0, size + Int64(line.count) + 1 > maximumFileSize {
                try await rotate(record.collectionID)
            }
        }
        if await reader.itemExists(at: url) {
            try await writer.appendLine(line, to: url)
        } else {
            // Creating the file with a full write sets the owner-only permissions.
            try await writer.write(line + Data([0x0A]), to: url, ownerOnly: true)
        }
    }

    /// Newest first, read from the current file and as many rotated files as needed.
    public func records(for collection: CollectionID, limit: Int) async throws(MacselectError) -> [RunRecord] {
        guard limit > 0 else { return [] }
        var result: [RunRecord] = []
        for url in files(for: collection) {
            guard result.count < limit else { break }
            // Older files go in front, so the line order stays chronological for the tie-break.
            result.insert(contentsOf: try await readRecords(at: url), at: 0)
        }
        return Array(sortedNewestFirst(result).prefix(limit))
    }

    /// The newest record that succeeded, with or without warnings.
    public func lastSuccessfulRun(for collection: CollectionID) async throws(MacselectError) -> RunRecord? {
        for url in files(for: collection) {
            let succeeded = try await readRecords(at: url).filter { record in
                record.outcome == .succeeded || record.outcome == .succeededWithWarnings
            }
            // Rotated files only contain older runs, so the first file with a success has the newest one.
            if let newest = sortedNewestFirst(succeeded).first { return newest }
        }
        return nil
    }

    /// Removes the current and all rotated history files of the collection.
    public func deleteHistory(for collection: CollectionID) async throws(MacselectError) {
        for url in files(for: collection) {
            try await writer.removeItem(at: url)
        }
    }

    // MARK: Files

    /// Current file first, then rotated files from newest to oldest.
    private func files(for collection: CollectionID) -> [URL] {
        [paths.historyFile(for: collection)]
            + (0..<archivedGenerations).map { archiveFile(for: collection, generation: $0 + 1) }
    }

    private func archiveFile(for collection: CollectionID, generation: Int) -> URL {
        paths.historyDirectory.appending(path: "\(collection).\(generation).jsonl")
    }

    private func rotate(_ collection: CollectionID) async throws(MacselectError) {
        let current = paths.historyFile(for: collection)
        guard archivedGenerations > 0 else {
            try await writer.removeItem(at: current)
            return
        }
        try await writer.removeItem(at: archiveFile(for: collection, generation: archivedGenerations))
        for generation in stride(from: archivedGenerations - 1, through: 1, by: -1) {
            let source = archiveFile(for: collection, generation: generation)
            if await reader.itemExists(at: source) {
                try await writer.moveItem(from: source, to: archiveFile(for: collection, generation: generation + 1))
            }
        }
        try await writer.moveItem(from: current, to: archiveFile(for: collection, generation: 1))
    }

    // MARK: Reading

    private func readRecords(at url: URL) async throws(MacselectError) -> [RunRecord] {
        guard await reader.itemExists(at: url) else { return [] }
        let data = try await writer.readData(at: url)
        let decoder = StoreCoding.decoder()
        var records: [RunRecord] = []
        var skipped = 0
        for line in data.split(separator: 0x0A, omittingEmptySubsequences: true) {
            if let record = try? decoder.decode(RunRecord.self, from: Data(line)) {
                records.append(record)
            } else {
                skipped += 1
            }
        }
        if skipped > 0 {
            StoreLog.logger.error("Skipped \(skipped) damaged lines in \(url.lastPathComponent, privacy: .private)")
        }
        return records
    }

    private func sortedNewestFirst(_ records: [RunRecord]) -> [RunRecord] {
        // Stable for equal start times: later lines (appended later) come first.
        records.enumerated()
            .sorted { lhs, rhs in
                lhs.element.startedAt == rhs.element.startedAt
                    ? lhs.offset > rhs.offset : lhs.element.startedAt > rhs.element.startedAt
            }
            .map(\.element)
    }
}
