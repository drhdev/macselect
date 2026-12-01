import Foundation
import MacselectModel

/// Paths inside a mounted image. Target paths come from the collection and must never leave the image.
enum ImageLayout {
    static let readmeFileName = "README.txt"

    /// The folder holding manifest and README.
    static func metadataFolder(in root: URL) -> URL {
        root.appending(path: Manifest.folderName, directoryHint: .isDirectory)
    }

    static func manifestURL(in root: URL) -> URL {
        metadataFolder(in: root).appending(path: Manifest.fileName, directoryHint: .notDirectory)
    }

    static func readmeURL(in root: URL) -> URL {
        metadataFolder(in: root).appending(path: readmeFileName, directoryHint: .notDirectory)
    }

    /// The URL of a target path below `root`.
    /// - Throws: `writeFailed` when the path is empty, absolute or contains `.` or `..` components.
    static func url(for targetPath: String, in root: URL, isDirectory: Bool = false) throws(MacselectError) -> URL {
        let components = targetPath.split(separator: "/", omittingEmptySubsequences: false)
        let isValid =
            !targetPath.isEmpty && !targetPath.hasPrefix("/")
            && components.allSatisfy { !$0.isEmpty && $0 != "." && $0 != ".." }
        guard isValid else {
            throw .writeFailed(path: targetPath, detail: "invalid target path")
        }
        return root.appending(path: targetPath, directoryHint: isDirectory ? .isDirectory : .notDirectory)
    }

    /// The parent folder of a target path, `nil` for top-level entries.
    static func parentPath(of targetPath: String) -> String? {
        guard let slash = targetPath.lastIndex(of: "/") else { return nil }
        return String(targetPath[..<slash])
    }
}
