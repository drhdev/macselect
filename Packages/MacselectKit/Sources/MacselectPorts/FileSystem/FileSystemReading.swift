import Foundation
import MacselectModel

/// Read-only access to the file system. Implemented by A5.
public protocol FileSystemReading: Sendable {
    /// Metadata of one item. Throws `sourceMissing` when it does not exist.
    func item(at url: URL) async throws(MacselectError) -> FileItem

    /// Direct children of a folder, sorted by name. Only the visible folder is loaded (CLAUDE.md 3a).
    func contentsOfDirectory(at url: URL, includeHidden: Bool) async throws(MacselectError) -> [FileItem]

    /// All files and folders below `url`, skipping excluded names, in deterministic order.
    /// Packages are descended into, because their content is backed up.
    func subtree(at url: URL, excluding patterns: [ExcludePattern]) async throws(MacselectError) -> [FileItem]

    func itemExists(at url: URL) async -> Bool
}
