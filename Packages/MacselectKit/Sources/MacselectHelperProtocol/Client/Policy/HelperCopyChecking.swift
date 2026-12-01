import Darwin

/// The parts of a copy request check that depend on root-owned files and real mounts.
public protocol HelperCopyChecking: Sendable {
    /// Loads the checked allowlist.
    func loadAllowlist() throws(HelperFailure) -> HelperAllowlist
    /// Checks the facts of the opened mount point for the caller.
    func checkMount(_ facts: MountFacts, callerUID: uid_t) throws(HelperFailure)
}

/// Production checks: `AllowlistFile.load` (root-owned) and `MountedImagePolicy.check`.
public struct ProductionCopyChecks: HelperCopyChecking {
    public let allowlistPath: String

    /// Creates the checks for one allowlist file.
    public init(allowlistPath: String) {
        self.allowlistPath = allowlistPath
    }

    public func loadAllowlist() throws(HelperFailure) -> HelperAllowlist {
        try AllowlistFile.load(from: allowlistPath)
    }

    public func checkMount(_ facts: MountFacts, callerUID: uid_t) throws(HelperFailure) {
        try MountedImagePolicy.check(facts, callerUID: callerUID)
    }
}
