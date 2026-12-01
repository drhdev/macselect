import Foundation
import MacselectModel

/// Text of `_macselect/README.txt`: what the image is, when it was made and how to restore it.
/// The file lives inside the image and is read without macselect, so it is plain English text.
enum ReadmeRenderer {
    static func render(_ manifest: Manifest) -> String {
        let totalBytes = manifest.entries.reduce(Int64(0)) { $0 + $1.size }
        let password: String
        switch manifest.password.ref {
        case .default:
            password = "the macselect default password (version \(manifest.password.version))"
        case .collection:
            password =
                "the own password of the collection “\(manifest.collectionName)” (version \(manifest.password.version))"
        }
        return """
            macselect backup “\(manifest.collectionName)”

            Created on \(manifest.createdAt.formatted(.iso8601)) on the Mac “\(manifest.hostName)” \
            with macselect \(manifest.appVersion).
            It contains \(manifest.entries.count) files (\(totalBytes.formatted(.byteCount(style: .file)))).
            This disk image is encrypted with AES-256 and protected by \(password).
            Without that password the content cannot be opened.

            How to restore
            1. Open the disk image and enter its password.
            2. Copy the files you need back. _macselect/manifest.json lists every file with its
               original path, size, modification date and SHA-256 checksum.
            3. Or open the image in macselect → Restore to search for files and restore them.

            """
    }
}
