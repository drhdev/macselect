import Foundation

/// Small helpers to build fixtures inside a `TestDirectory`.
enum TestFiles {
    @discardableResult
    static func file(_ relativePath: String, in directory: URL, contents: String = "") throws -> URL {
        try file(relativePath, in: directory, data: Data(contents.utf8))
    }

    @discardableResult
    static func file(_ relativePath: String, in directory: URL, data: Data) throws -> URL {
        let url = directory.appending(path: relativePath)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
        return url
    }

    @discardableResult
    static func folder(_ relativePath: String, in directory: URL) throws -> URL {
        let url = directory.appending(path: relativePath, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func permissions(of url: URL) throws -> Int {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false))
        return (attributes[.posixPermissions] as? NSNumber)?.intValue ?? -1
    }

    static func setPermissions(_ mode: Int, of url: URL) throws {
        try FileManager.default.setAttributes(
            [.posixPermissions: mode], ofItemAtPath: url.path(percentEncoded: false))
    }

    /// Deterministic pseudo-random bytes, so multi-chunk tests are reproducible.
    static func bytes(count: Int, seed: UInt64 = 0x9E37_79B9_7F4A_7C15) -> Data {
        var state = seed
        var data = Data(count: count)
        data.withUnsafeMutableBytes { buffer in
            for index in 0..<count {
                state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                buffer[index] = UInt8(truncatingIfNeeded: state >> 33)
            }
        }
        return data
    }

    /// Relative paths of items below `base`, independent of `/private` prefixes and trailing slashes.
    static func relativePaths(_ urls: [URL], below base: URL) -> [String] {
        urls.map { relativePath($0, below: base) }
    }

    static func relativePath(_ url: URL, below base: URL) -> String {
        let basePath = canonical(base)
        let prefix = basePath + "/"
        let path = canonical(url)
        return path.hasPrefix(prefix) ? String(path.dropFirst(prefix.count)) : path
    }

    /// The path with symbolic links resolved and without a trailing slash.
    static func canonical(_ url: URL) -> String {
        let path = url.resolvingSymlinksInPath().path(percentEncoded: false)
        return path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
    }
}
