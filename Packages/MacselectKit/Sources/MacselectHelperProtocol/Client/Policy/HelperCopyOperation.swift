import Darwin
import Foundation

/// The one task of the helper: check a `copyAllowlisted` request completely, then copy (concept §12.5).
///
/// Order: decode the request → load the root-owned allowlist → authorize every source → open and check
/// the mount point → copy. Nothing is copied unless every source is allowed and the target is a
/// macselect image of the caller, so the reply always covers all files in request order.
public struct HelperCopyOperation: Sendable {
    /// The checks that need root-owned state or a real mount; replaced in tests.
    public var checks: any HelperCopyChecking
    /// Resolves symbolic links of sources and allowlist entries.
    public var resolve: @Sendable (String) -> String?

    /// Creates the operation with the production checks.
    /// - Parameter allowlistPath: path of `allowlist.json` (from `HelperConfiguration`).
    public init(allowlistPath: String) {
        self.init(checks: ProductionCopyChecks(allowlistPath: allowlistPath))
    }

    /// Creates the operation with explicit seams, for tests.
    /// - Parameters:
    ///   - checks: allowlist loading and mount policy.
    ///   - resolve: symbolic link resolution.
    public init(
        checks: any HelperCopyChecking, resolve: @escaping @Sendable (String) -> String? = SourceAuthorization.realPath
    ) {
        self.checks = checks
        self.resolve = resolve
    }

    /// Runs one request.
    /// - Parameters:
    ///   - sourcePaths: raw XPC argument.
    ///   - targetPaths: raw XPC argument.
    ///   - mountPoint: raw XPC argument.
    ///   - callerUID: effective user of the verified caller.
    /// - Returns: one result per file, in request order.
    /// - Throws: the first failure; files copied before a copy failure stay in the image (the run removes it).
    public func run(sourcePaths: [String], targetPaths: [String], mountPoint: String, callerUID: uid_t)
        throws(HelperFailure) -> [HelperCopyResult]
    {
        let request = try HelperCopyRequest(sourcePaths: sourcePaths, targetPaths: targetPaths, mountPoint: mountPoint)
        let authorization = SourceAuthorization(allowlist: try checks.loadAllowlist(), resolve: resolve)
        var resolved: [String] = []
        resolved.reserveCapacity(request.items.count)
        for item in request.items {
            resolved.append(try authorization.authorize(item.sourcePath))
        }
        let mount = try MountInspector.open(request.mountPoint)
        try checks.checkMount(mount.facts, callerUID: callerUID)
        var results: [HelperCopyResult] = []
        results.reserveCapacity(request.items.count)
        for (item, source) in zip(request.items, resolved) {
            results.append(
                try SecureFileCopier.copy(
                    resolvedSource: source, authorization: authorization, item: item, into: mount,
                    folderOwner: callerUID))
        }
        return results
    }

    /// Encodes results for the XPC reply.
    /// - Parameter results: the copy results.
    /// - Returns: JSON data.
    /// - Throws: `copyFailed` if encoding fails.
    public static func encode(_ results: [HelperCopyResult]) throws(HelperFailure) -> Data {
        do {
            return try JSONEncoder().encode(results)
        } catch {
            throw HelperFailure(.copyFailed, detail: "results could not be encoded")
        }
    }
}
