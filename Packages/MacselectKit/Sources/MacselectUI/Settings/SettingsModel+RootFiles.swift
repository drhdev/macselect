import Foundation
import MacselectModel
import MacselectPorts

/// The helper's allowlist (concept §12.5): which root-owned files it may read. The list is defined with the
/// administrator password and replaced as a whole, so it always holds the root files of every collection.
extension SettingsModel {
    /// Resolves every collection and collects the files that only root can read. Read-only.
    func findRootFiles() async {
        if !appModel.isLoaded { await appModel.load() }
        var files = Set<URL>()
        for collection in appModel.collections {
            guard let resolved = try? await appModel.services.resolver.resolve(collection) else { continue }
            for entry in resolved.entries where entry.status == .needsRoot {
                files.insert(entry.sourceURL)
            }
        }
        rootFiles = files.sorted { $0.path(percentEncoded: false) < $1.path(percentEncoded: false) }
    }

    /// Writes the root files of all collections to the helper's allowlist; macOS asks for the administrator
    /// password. Only on a button click.
    func approveRootFiles() async {
        await findRootFiles()
        guard let files = rootFiles, !files.isEmpty else { return }
        isWorking = true
        defer { isWorking = false }
        do throws(MacselectError) {
            try await appModel.services.privilegedReader.updateAllowlist(files)
            approvedRootFileCount = files.count
        } catch {
            self.error = error
        }
    }
}
