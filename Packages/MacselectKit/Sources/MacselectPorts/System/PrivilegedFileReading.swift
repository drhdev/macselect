import Foundation
import MacselectModel

public enum HelperStatus: Hashable, Sendable {
    case notInstalled
    /// Registered via `SMAppService.daemon`, waiting for approval in System Settings.
    case requiresApproval
    case installed(version: String)
    case outdated(version: String)
}

/// One root-owned file to copy into the mounted image.
public struct PrivilegedCopyItem: Hashable, Sendable {
    public var source: URL
    /// Path relative to the image root.
    public var targetPath: String

    public init(source: URL, targetPath: String) {
        self.source = source
        self.targetPath = targetPath
    }
}

/// Copies allowlisted root-owned files into an image macselect mounted, via the XPC helper
/// (concept §12.5). Implemented by C3.
public protocol PrivilegedFileReading: Sendable {
    func helperStatus() async -> HelperStatus
    /// Registers the helper via `SMAppService.daemon`; only on explicit user action.
    func registerHelper() async throws(MacselectError)
    func unregisterHelper() async throws(MacselectError)
    /// Asks for admin approval and writes the root-owned allowlist.
    func updateAllowlist(_ paths: [URL]) async throws(MacselectError)
    func copy(_ items: [PrivilegedCopyItem], into image: MountedImage) async throws(MacselectError) -> [CopyResult]
}
