import Foundation

/// XPC contract between the app and `macselect-helper` (concept §12.5).
///
/// The helper does exactly one thing: copy allowlisted root-owned files into an image that macselect
/// mounted. No shell, no other commands. Errors come back as `NSError` with domain `HelperErrorDomain`.
@objc public protocol HelperXPCProtocol {
    /// Version string of the running helper, used to detect outdated installations.
    func version() async -> String

    /// Copies files into a mounted image.
    /// - Parameters:
    ///   - sourcePaths: absolute paths; each must be on the allowlist.
    ///   - targetPaths: paths relative to the image root, same order as `sourcePaths`.
    ///   - mountPoint: mount point of an image attached by macselect.
    /// - Returns: JSON-encoded `[HelperCopyResult]`.
    /// - Throws: `NSError` in `HelperConstants.errorDomain` with a `HelperErrorCode`.
    func copyAllowlisted(sourcePaths: [String], targetPaths: [String], intoMountedImage mountPoint: String)
        async throws -> Data
}

/// Names shared by app, helper and scripts.
public enum HelperConstants {
    public static let machServiceName = "local.macselect.helper"
    public static let developmentMachServiceName = "local.macselect.helper.dev"
    /// Root-owned, written only after admin approval.
    public static let allowlistPath = "/Library/Application Support/macselect/allowlist.json"
    public static let developmentAllowlistPath = "/Library/Application Support/macselect-dev/allowlist.json"
    public static let launchDaemonPlistName = "local.macselect.helper.plist"
    public static let developmentLaunchDaemonPlistName = "local.macselect.helper.dev.plist"
    public static let errorDomain = "HelperErrorDomain"
}

/// Error codes of `HelperConstants.errorDomain`.
public enum HelperErrorCode: Int, Sendable {
    case callerRejected = 1
    case pathNotAllowlisted = 2
    case notAMacselectImage = 3
    case copyFailed = 4
    case invalidRequest = 5
}
