import Foundation

/// A private folder `$TMPDIR/macselect-test-<UUID>` for stage-1 tests that need real files.
/// It is always removed, also when the body throws (CLAUDE.md §7).
public enum TestDirectory {
    public static let prefix = "macselect-test-"

    /// Creates the folder, runs `body` and removes the folder afterwards.
    /// - Parameter body: receives the folder URL.
    /// - Returns: the value of `body`.
    /// - Throws: whatever `body` or the folder creation throws.
    public static func with<Result>(_ body: (URL) async throws -> Result) async throws -> Result {
        let url = FileManager.default.temporaryDirectory
            .appending(path: prefix + UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: url) }
        return try await body(url)
    }
}
