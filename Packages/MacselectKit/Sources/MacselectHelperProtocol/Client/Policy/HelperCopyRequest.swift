import Foundation

/// A decoded and syntactically checked `copyAllowlisted` request.
///
/// Checks only the shape of the request (counts, absolute and relative paths, no `..`). Whether a source
/// is allowlisted and whether the mount point is a macselect image is decided by `SourceAuthorization`
/// and `MountedImagePolicy`. The app runs the same check before it sends a request.
public struct HelperCopyRequest: Hashable, Sendable {
    /// Upper bound for files per request; a larger run sends several requests.
    public static let maximumItemCount = 10_000

    /// One file to copy.
    public struct Item: Hashable, Sendable {
        /// Absolute path of the root-owned source.
        public var sourcePath: String
        /// Path components below the image root, without empty, `.` or `..` components.
        public var targetComponents: [String]

        /// The target path relative to the image root.
        public var targetPath: String { targetComponents.joined(separator: "/") }
    }

    public var items: [Item]
    /// Absolute path of the mount point as sent by the app.
    public var mountPoint: String

    /// Decodes the raw XPC arguments.
    /// - Parameters:
    ///   - sourcePaths: absolute source paths.
    ///   - targetPaths: target paths relative to the image root, same order as `sourcePaths`.
    ///   - mountPoint: absolute path of the mount point.
    /// - Throws: `invalidRequest` with the offending path.
    public init(sourcePaths: [String], targetPaths: [String], mountPoint: String) throws(HelperFailure) {
        guard !sourcePaths.isEmpty, sourcePaths.count == targetPaths.count else {
            throw HelperFailure(.invalidRequest, detail: "source and target counts differ or are empty")
        }
        guard sourcePaths.count <= Self.maximumItemCount else {
            throw HelperFailure(.invalidRequest, detail: "too many files in one request")
        }
        guard Self.isCleanAbsolutePath(mountPoint), mountPoint != "/" else {
            throw HelperFailure(.invalidRequest, path: mountPoint, detail: "mount point is not a clean absolute path")
        }
        var seenTargets: Set<String> = []
        var items: [Item] = []
        items.reserveCapacity(sourcePaths.count)
        for (source, target) in zip(sourcePaths, targetPaths) {
            guard Self.isCleanAbsolutePath(source), source != "/" else {
                throw HelperFailure(.invalidRequest, path: source, detail: "source is not a clean absolute path")
            }
            guard let components = Self.relativeComponents(target) else {
                throw HelperFailure(.invalidRequest, path: target, detail: "target is not a clean relative path")
            }
            let joined = components.joined(separator: "/")
            guard seenTargets.insert(joined).inserted else {
                throw HelperFailure(.invalidRequest, path: target, detail: "target appears twice")
            }
            items.append(Item(sourcePath: source, targetComponents: components))
        }
        self.items = items
        self.mountPoint = mountPoint
    }

    // MARK: - Path rules

    /// Absolute, no empty, `.` or `..` components, no NUL, at most `PATH_MAX` bytes.
    static func isCleanAbsolutePath(_ path: String) -> Bool {
        guard path.hasPrefix("/"), isAcceptableString(path) else { return false }
        if path == "/" { return true }
        let components = path.dropFirst().split(separator: "/", omittingEmptySubsequences: false)
        return components.allSatisfy { !$0.isEmpty && $0 != "." && $0 != ".." }
    }

    /// Splits a relative target path; `nil` if it is absolute, empty or contains `.`/`..`/empty components.
    static func relativeComponents(_ path: String) -> [String]? {
        guard !path.isEmpty, !path.hasPrefix("/"), isAcceptableString(path) else { return nil }
        let components = path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard components.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." && $0.utf8.count <= Int(NAME_MAX) })
        else { return nil }
        return components
    }

    private static func isAcceptableString(_ path: String) -> Bool {
        !path.utf8.contains(0) && path.utf8.count < Int(PATH_MAX)
    }
}
