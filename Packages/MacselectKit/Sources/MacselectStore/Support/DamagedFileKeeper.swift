import Foundation
import MacselectModel
import MacselectPorts

/// Keeps damaged or superseded files instead of overwriting them.
///
/// Damaged files are moved into `AppPaths.quarantineDirectory` under a time-stamped name,
/// so a later save can never destroy what the user may still want to recover.
struct DamagedFileKeeper: Sendable {
    let paths: AppPaths
    let reader: any FileSystemReading
    let writer: any FileWriting
    let now: @Sendable () -> Date

    /// Moves a damaged file into quarantine.
    /// - Parameter url: the damaged file.
    /// - Returns: where the file now lives.
    /// - Throws: `writeFailed` when the quarantine folder can't be created or the file can't be moved.
    @discardableResult
    func quarantine(_ url: URL) async throws(MacselectError) -> URL {
        try await writer.createDirectory(at: paths.quarantineDirectory, ownerOnly: true)
        let target = await uniqueURL(in: paths.quarantineDirectory, for: url, label: timestamp())
        try await writer.moveItem(from: url, to: target)
        StoreLog.logger.error(
            "Moved damaged file \(url.lastPathComponent, privacy: .private) to quarantine")
        return target
    }

    /// Writes a copy of the original bytes next to the file before it is rewritten by a migration.
    /// The copy has the extension `.bak`, so it is never loaded as a collection.
    /// - Parameters:
    ///   - data: the original file content.
    ///   - url: the file that will be rewritten.
    ///   - version: the schema version of the original.
    /// - Throws: `writeFailed` when the copy can't be written.
    func keepBackup(of data: Data, for url: URL, version: Int) async throws(MacselectError) {
        let stem = url.deletingPathExtension().lastPathComponent
        let directory = url.deletingLastPathComponent()
        var target = directory.appending(path: "\(stem).v\(version).bak")
        var counter = 2
        while await reader.itemExists(at: target) {
            target = directory.appending(path: "\(stem).v\(version)-\(counter).bak")
            counter += 1
        }
        try await writer.write(data, to: target, ownerOnly: true)
    }

    // MARK: Helpers

    private func timestamp() -> String {
        now().formatted(
            Date.ISO8601FormatStyle(dateSeparator: .omitted, dateTimeSeparator: .standard, timeSeparator: .omitted))
    }

    private func uniqueURL(in directory: URL, for url: URL, label: String) async -> URL {
        let stem = url.deletingPathExtension().lastPathComponent
        let suffix = url.pathExtension.isEmpty ? "" : ".\(url.pathExtension)"
        var candidate = directory.appending(path: "\(stem)-\(label)\(suffix)")
        var counter = 2
        while await reader.itemExists(at: candidate) {
            candidate = directory.appending(path: "\(stem)-\(label)-\(counter)\(suffix)")
            counter += 1
        }
        return candidate
    }
}
