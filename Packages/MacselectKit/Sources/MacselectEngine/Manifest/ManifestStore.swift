import Foundation
import MacselectModel
import MacselectPorts

/// Writes manifest and README into a mounted image and reads the manifest of a continuous archive.
struct ManifestStore: Sendable {
    let fileWriter: any FileWriting

    /// Writes `_macselect/manifest.json` and `_macselect/README.txt` below `root`.
    func write(_ manifest: Manifest, into root: URL) async throws(MacselectError) {
        try await fileWriter.createDirectory(at: ImageLayout.metadataFolder(in: root), ownerOnly: false)
        try await fileWriter.write(
            ManifestCoding.encode(manifest), to: ImageLayout.manifestURL(in: root), ownerOnly: false)
        try await fileWriter.write(
            Data(ReadmeRenderer.render(manifest).utf8), to: ImageLayout.readmeURL(in: root), ownerOnly: false)
    }

    /// The manifest below `root`, or `nil` when there is none or it cannot be read.
    func read(in root: URL) async -> Manifest? {
        do {
            return try ManifestCoding.decode(await fileWriter.readData(at: ImageLayout.manifestURL(in: root)))
        } catch {
            return nil
        }
    }
}
