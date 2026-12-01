import Foundation
import MacselectHelperProtocol

/// Creates the root-owned folder of `allowlist.json` so the app can write the file with `authopen`,
/// which cannot create folders. The file itself is never written by the helper.
enum AllowlistFolder {
    static func prepare(for configuration: HelperConfiguration) {
        let folder = (configuration.allowlistPath as NSString).deletingLastPathComponent
        guard FileOwnership.of(path: folder) == nil else { return }
        do {
            try FileManager.default.createDirectory(
                atPath: folder, withIntermediateDirectories: false,
                attributes: [.posixPermissions: 0o755, .ownerAccountID: 0, .groupOwnerAccountID: 0])
        } catch {
            MacselectHelper.logger.error(
                "Cannot create the allowlist folder: \(error.localizedDescription, privacy: .public)")
        }
    }
}
