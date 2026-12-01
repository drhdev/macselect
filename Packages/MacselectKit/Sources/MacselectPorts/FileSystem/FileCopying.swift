import Foundation
import MacselectModel

/// Result of copying one file.
public struct CopyResult: Hashable, Sendable {
    public var bytes: Int64
    /// Lowercase hex SHA-256 of the copied content.
    public var sha256: String

    public init(bytes: Int64, sha256: String) {
        self.bytes = bytes
        self.sha256 = sha256
    }
}

/// Copies files with their metadata (permissions, dates, extended attributes, ACLs, tags) via `copyfile(3)`
/// and computes SHA-256 while streaming. Implemented by A5.
public protocol FileCopying: Sendable {
    /// Copies one file. `progress` receives the bytes copied so far; callers throttle display updates.
    /// Checks for task cancellation between chunks.
    func copyFile(
        from source: URL,
        to destination: URL,
        progress: @escaping @Sendable (Int64) -> Void
    ) async throws(MacselectError) -> CopyResult

    /// Streams a file and returns its SHA-256 in lowercase hex.
    func sha256(of url: URL) async throws(MacselectError) -> String
}
