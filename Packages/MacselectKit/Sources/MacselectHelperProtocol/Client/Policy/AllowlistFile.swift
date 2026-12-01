import Darwin
import Foundation

/// Loads `allowlist.json` only if root really owns it (concept §12.5).
///
/// The file and every folder above it must belong to a trusted owner (root in production), must not be
/// writable by group or others and must not be a symbolic link. Otherwise someone other than an
/// administrator could have changed which files the helper reads, and the helper refuses to work.
public enum AllowlistFile {
    /// Upper bound for the file size; a real allowlist has a few hundred bytes.
    public static let maximumSize = 1 << 20

    /// Checks ownership facts of the file and of its ancestors.
    /// - Parameters:
    ///   - file: facts of the allowlist file itself.
    ///   - ancestors: facts of every folder from the parent up to `/`.
    ///   - trustedOwners: owners that may own the file and its folders, `[0]` in production.
    ///   - path: used in the failure.
    /// - Throws: `pathNotAllowlisted` with a detail that names the broken rule.
    public static func checkOwnership(
        file: FileOwnership, ancestors: [FileOwnership], trustedOwners: Set<uid_t>, path: String
    ) throws(HelperFailure) {
        guard file.kind == .regularFile, file.linkCount == 1 else {
            throw HelperFailure(.pathNotAllowlisted, path: path, detail: "allowlist is not a plain file")
        }
        guard trustedOwners.contains(file.ownerUID), !file.isWritableByOthers else {
            throw HelperFailure(.pathNotAllowlisted, path: path, detail: "allowlist is not owned by root")
        }
        for folder in ancestors {
            guard folder.kind == .directory, trustedOwners.contains(folder.ownerUID), !folder.isWritableByOthers else {
                throw HelperFailure(.pathNotAllowlisted, path: path, detail: "allowlist folder is not owned by root")
            }
        }
    }

    /// Decodes the JSON content.
    /// - Parameters:
    ///   - data: the file content.
    ///   - path: used in the failure.
    /// - Returns: the allowlist with normalized entries (only clean absolute paths survive).
    /// - Throws: `pathNotAllowlisted` if the content is not a valid allowlist of the current version.
    public static func decode(_ data: Data, path: String) throws(HelperFailure) -> HelperAllowlist {
        guard data.count <= maximumSize else {
            throw HelperFailure(.pathNotAllowlisted, path: path, detail: "allowlist is too large")
        }
        let allowlist: HelperAllowlist
        do {
            allowlist = try JSONDecoder().decode(HelperAllowlist.self, from: data)
        } catch {
            throw HelperFailure(.pathNotAllowlisted, path: path, detail: "allowlist is not valid JSON")
        }
        guard allowlist.version == HelperAllowlist.currentVersion else {
            throw HelperFailure(.pathNotAllowlisted, path: path, detail: "unsupported allowlist version")
        }
        let paths = allowlist.paths.map(normalized).filter { HelperCopyRequest.isCleanAbsolutePath($0) && $0 != "/" }
        return HelperAllowlist(paths: paths)
    }

    /// Encodes an allowlist the way the app writes it (sorted, unique entries).
    /// - Parameter paths: absolute paths.
    /// - Returns: JSON data.
    /// - Throws: `invalidRequest` if a path is not a clean absolute path.
    public static func encode(_ paths: [String]) throws(HelperFailure) -> Data {
        let cleaned = paths.map(normalized)
        for path in cleaned where !HelperCopyRequest.isCleanAbsolutePath(path) || path == "/" {
            throw HelperFailure(.invalidRequest, path: path, detail: "allowlist entry is not a clean absolute path")
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            return try encoder.encode(HelperAllowlist(paths: Array(Set(cleaned)).sorted()))
        } catch {
            throw HelperFailure(.invalidRequest, detail: "allowlist could not be encoded")
        }
    }

    /// Reads and checks the allowlist from disk.
    /// - Parameters:
    ///   - path: absolute path, e.g. `HelperConfiguration.allowlistPath`.
    ///   - trustedOwners: `[0]` in production.
    /// - Returns: the allowlist.
    /// - Throws: `pathNotAllowlisted` when the file is missing, not root-owned or invalid.
    public static func load(from path: String, trustedOwners: Set<uid_t> = [0]) throws(HelperFailure) -> HelperAllowlist
    {
        guard HelperCopyRequest.isCleanAbsolutePath(path) else {
            throw HelperFailure(.pathNotAllowlisted, path: path, detail: "allowlist path is not absolute")
        }
        let ancestors = ancestorPaths(of: path).map(FileOwnership.of(path:))
        guard ancestors.allSatisfy({ $0 != nil }) else {
            throw HelperFailure(.pathNotAllowlisted, path: path, detail: "allowlist folder is missing")
        }
        let descriptor = open(path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
        guard descriptor >= 0 else {
            throw HelperFailure(.pathNotAllowlisted, path: path, detail: "allowlist missing (errno \(errno))")
        }
        defer { close(descriptor) }
        guard let file = FileOwnership.of(descriptor: descriptor) else {
            throw HelperFailure(.pathNotAllowlisted, path: path, detail: "allowlist cannot be inspected")
        }
        try checkOwnership(file: file, ancestors: ancestors.compactMap { $0 }, trustedOwners: trustedOwners, path: path)
        return try decode(try readAll(descriptor, path: path), path: path)
    }

    // MARK: - Helpers

    /// Folders from the parent of `path` up to and including `/`.
    static func ancestorPaths(of path: String) -> [String] {
        var components = path.split(separator: "/").map(String.init)
        var result: [String] = []
        while !components.isEmpty {
            components.removeLast()
            result.append("/" + components.joined(separator: "/"))
        }
        return result
    }

    /// Removes a trailing slash so `"/etc/ssh/"` and `"/etc/ssh"` mean the same.
    static func normalized(_ path: String) -> String {
        guard path.count > 1, path.hasSuffix("/") else { return path }
        return String(path.dropLast())
    }

    private static func readAll(_ descriptor: Int32, path: String) throws(HelperFailure) -> Data {
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 64 * 1024)
        while true {
            let count = buffer.withUnsafeMutableBytes { read(descriptor, $0.baseAddress, $0.count) }
            if count == 0 { return data }
            guard count > 0 else {
                throw HelperFailure(.pathNotAllowlisted, path: path, detail: "allowlist read failed (errno \(errno))")
            }
            data.append(contentsOf: buffer[0..<count])
            guard data.count <= maximumSize else {
                throw HelperFailure(.pathNotAllowlisted, path: path, detail: "allowlist is too large")
            }
        }
    }
}
