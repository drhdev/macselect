import Foundation

/// Why a call to the helper did not produce a result.
public enum HelperConnectionError: Error, Hashable, Sendable {
    /// The helper is not running, not installed, failed the signature check or did not answer.
    case unavailable(detail: String)
    /// The helper answered with a failure.
    case rejected(HelperFailure)
}

/// The two calls of the XPC contract, as a seam for tests. `XPCHelperConnector` is the real one.
public protocol HelperConnecting: Sendable {
    /// Calls `HelperXPCProtocol.version()`.
    func version() async throws(HelperConnectionError) -> String
    /// Calls `HelperXPCProtocol.copyAllowlisted(sourcePaths:targetPaths:intoMountedImage:)`.
    func copyAllowlisted(sourcePaths: [String], targetPaths: [String], mountPoint: String)
        async throws(HelperConnectionError) -> Data
}
