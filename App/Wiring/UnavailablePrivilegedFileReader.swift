import Foundation
import MacselectModel
import MacselectPorts

/// Stand-in for the root helper client until C3's client (`MacselectHelperProtocol/Client/`) is wired.
/// Reports the helper as not installed and refuses every change; it never talks to the system.
nonisolated struct UnavailablePrivilegedFileReader: PrivilegedFileReading {
    func helperStatus() async -> HelperStatus { .notInstalled }

    func registerHelper() async throws(MacselectError) { throw .helperNotInstalled }

    func unregisterHelper() async throws(MacselectError) { throw .helperNotInstalled }

    func updateAllowlist(_ paths: [URL]) async throws(MacselectError) { throw .helperNotInstalled }

    func copy(_ items: [PrivilegedCopyItem], into image: MountedImage) async throws(MacselectError) -> [CopyResult] {
        throw .helperNotInstalled
    }
}
