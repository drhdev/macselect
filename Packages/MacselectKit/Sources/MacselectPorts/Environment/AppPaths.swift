import Foundation
import MacselectModel

/// All directories macselect uses. The only place paths below `~/Library` are built (CLAUDE.md §4).
///
/// `MACSELECT_HOME` redirects everything into a test folder. Development builds default to
/// `macselect-dev` so they never touch the data of an installed release.
public struct AppPaths: Hashable, Sendable {
    public static let homeOverrideVariable = "MACSELECT_HOME"

    /// Root folder for all app data.
    public let root: URL
    /// The user's home directory, used to expand `~` in source paths.
    public let userHome: URL
    /// Base for temporary sparse images during a run.
    public let temporaryRoot: URL

    public init(root: URL, userHome: URL, temporaryRoot: URL) {
        self.root = root
        self.userHome = userHome
        self.temporaryRoot = temporaryRoot
    }

    /// Computes the paths from the process environment without touching the file system.
    /// - Parameters:
    ///   - environment: usually `ProcessInfo.processInfo.environment`.
    ///   - applicationSupport: the user's `Application Support` folder.
    ///   - userHome: the user's home folder.
    ///   - temporaryDirectory: the per-user temporary directory.
    ///   - isDevelopmentBuild: `true` for the `.dev` bundle identifier.
    /// - Returns: the paths for this process.
    public static func resolve(
        environment: [String: String],
        applicationSupport: URL,
        userHome: URL,
        temporaryDirectory: URL,
        isDevelopmentBuild: Bool
    ) -> AppPaths {
        if let override = environment[homeOverrideVariable], !override.isEmpty {
            let root = URL(filePath: override, directoryHint: .isDirectory)
            return AppPaths(root: root, userHome: userHome, temporaryRoot: root.appending(path: "tmp"))
        }
        let folderName = isDevelopmentBuild ? "macselect-dev" : "macselect"
        return AppPaths(
            root: applicationSupport.appending(path: folderName, directoryHint: .isDirectory),
            userHome: userHome,
            temporaryRoot: temporaryDirectory.appending(path: folderName, directoryHint: .isDirectory)
        )
    }

    /// One JSON file per collection.
    public var collectionsDirectory: URL { root.appending(path: "Collections", directoryHint: .isDirectory) }
    /// One JSON Lines file per collection.
    public var historyDirectory: URL { root.appending(path: "History", directoryHint: .isDirectory) }
    /// Safety copies of damaged files.
    public var quarantineDirectory: URL { root.appending(path: "Damaged", directoryHint: .isDirectory) }
    public var settingsFile: URL { root.appending(path: "settings.json") }
    /// Temporary sparse images; orphans are removed at the next launch.
    public var temporaryImagesDirectory: URL {
        temporaryRoot.appending(path: "Images", directoryHint: .isDirectory)
    }

    public func collectionFile(for id: CollectionID) -> URL {
        collectionsDirectory.appending(path: "\(id).json")
    }

    public func historyFile(for id: CollectionID) -> URL {
        historyDirectory.appending(path: "\(id).jsonl")
    }
}
