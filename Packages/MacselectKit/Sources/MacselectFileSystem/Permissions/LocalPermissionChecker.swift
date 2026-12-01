import Foundation
import MacselectPorts

/// Detects Full Disk Access by trying to open folders and files that privacy protection guards.
///
/// The check only opens and closes the probes, read-only; it never reads content or changes anything.
/// A single probe that opens means access is granted. When no probe opens, access counts as missing.
public struct LocalPermissionChecker: PermissionChecking {
    private let probes: [URL]

    /// Creates a checker with explicit probes, e.g. for tests.
    public init(probes: [URL]) {
        self.probes = probes
    }

    /// Creates a checker with the usual protected locations of `userHome` (from `AppPaths.userHome`).
    public init(userHome: URL) {
        self.init(probes: Self.defaultProbes(userHome: userHome))
    }

    /// Locations that are only readable with Full Disk Access on current macOS.
    public static func defaultProbes(userHome: URL) -> [URL] {
        [
            userHome.appending(path: "Library/Safari", directoryHint: .isDirectory),
            userHome.appending(path: "Library/Mail", directoryHint: .isDirectory),
            userHome.appending(path: "Library/Messages", directoryHint: .isDirectory),
            userHome.appending(path: "Library/Application Support/com.apple.TCC/TCC.db"),
            URL(filePath: "/Library/Application Support/com.apple.TCC/TCC.db"),
        ]
    }

    public func hasFullDiskAccess() async -> Bool {
        let granted = probes.contains { FileAccessProbe.probe(path: FileSystemFailure.path(of: $0)) == .readable }
        fileSystemLogger.debug("Full Disk Access probe result: \(granted, privacy: .public)")
        return granted
    }
}
