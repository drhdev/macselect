import Foundation
import MacselectModel
import MacselectPorts

/// Chooses the final image format (concept §12.2): already compressed content is not compressed again.
enum CompressionPolicy {
    /// File extensions whose content is already compressed.
    static let compressedExtensions: Set<String> = [
        "jpg", "jpeg", "heic", "heif", "png", "gif", "webp", "avif",
        "mp4", "mov", "m4v", "mkv", "avi", "mp3", "m4a", "aac", "flac",
        "zip", "gz", "tgz", "bz2", "xz", "7z", "rar", "zst", "dmg", "sparseimage", "pkg", "xip",
        "enpassbackup",
    ]

    /// Share of bytes above which `automatic` skips compression.
    static let compressedShareThreshold = 0.5

    static func format(for compression: Action.Compression, entries: [ResolvedEntry]) -> FinalImageFormat {
        switch compression {
        case .on: return .compressed
        case .off: return .readOnly
        case .automatic:
            let files = entries.filter { !$0.isDirectory }
            let total = files.reduce(Int64(0)) { $0 + $1.size }
            guard total > 0 else { return .compressed }
            let compressed =
                files
                .filter { compressedExtensions.contains($0.sourceURL.pathExtension.lowercased()) }
                .reduce(Int64(0)) { $0 + $1.size }
            return Double(compressed) / Double(total) > compressedShareThreshold ? .readOnly : .compressed
        }
    }
}
