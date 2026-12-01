import Foundation
import MacselectModel

/// Reads `_macselect/manifest.json` from a mounted image with the shared `ManifestCoding`, the same
/// configuration the run pipeline writes with.
nonisolated enum ManifestReader {
    /// Location of the manifest inside a mounted image.
    static func manifestURL(in mountPoint: URL) -> URL {
        mountPoint.appending(path: Manifest.folderName, directoryHint: .isDirectory)
            .appending(path: Manifest.fileName)
    }

    /// - Parameters:
    ///   - data: the content of `manifest.json`.
    ///   - url: its location, for the error message.
    /// - Returns: the manifest.
    /// - Throws: `readFailed` when it is not a macselect manifest, `unsupportedSchemaVersion`
    ///   when a newer macselect wrote it.
    static func decode(_ data: Data, from url: URL) throws(MacselectError) -> Manifest {
        try ManifestCoding.decode(data, path: url.path(percentEncoded: false))
    }
}
