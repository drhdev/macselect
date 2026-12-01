import Darwin

/// Decides whether the helper may read a source path.
///
/// Symbolic links are resolved on both sides before matching: the allowlist entry `/etc/hosts` becomes
/// `/private/etc/hosts`, and a requested path is matched by where it really points. So a link inside an
/// allowlisted folder that points elsewhere (e.g. to `/private/etc/master.passwd`) is rejected.
public struct SourceAuthorization: Sendable {
    /// Allowlist with every entry resolved through `resolve`.
    public let resolvedAllowlist: HelperAllowlist
    private let resolve: @Sendable (String) -> String?

    /// Creates the authorization for one request.
    /// - Parameters:
    ///   - allowlist: the checked allowlist from `AllowlistFile`.
    ///   - resolve: resolves symbolic links (default: `realpath(3)`); `nil` when the path does not exist.
    public init(allowlist: HelperAllowlist, resolve: @escaping @Sendable (String) -> String? = Self.realPath) {
        self.resolve = resolve
        self.resolvedAllowlist = HelperAllowlist(paths: allowlist.paths.map { resolve($0) ?? $0 })
    }

    /// Resolves a requested path and checks it against the allowlist.
    /// - Parameter requested: an absolute path from the request.
    /// - Returns: the resolved path to open.
    /// - Throws: `pathNotAllowlisted` when it is not allowed, `copyFailed` when it does not exist.
    public func authorize(_ requested: String) throws(HelperFailure) -> String {
        guard HelperCopyRequest.isCleanAbsolutePath(requested) else {
            throw HelperFailure(.pathNotAllowlisted, path: requested, detail: "not a clean absolute path")
        }
        guard let resolved = resolve(requested) else {
            throw HelperFailure(.copyFailed, path: requested, detail: "source does not exist")
        }
        guard isAllowed(resolved: resolved) else {
            throw HelperFailure(.pathNotAllowlisted, path: requested, detail: "not on the allowlist")
        }
        return resolved
    }

    /// Whether an already resolved path is allowed, e.g. the path of an open descriptor (`F_GETPATH`).
    public func isAllowed(resolved: String) -> Bool {
        resolvedAllowlist.allows(resolved)
    }

    /// `realpath(3)`; `nil` if the path cannot be resolved.
    public static let realPath: @Sendable (String) -> String? = { path in
        guard let resolved = Darwin.realpath(path, nil) else { return nil }
        defer { free(resolved) }
        return String(validatingCString: resolved)
    }
}
