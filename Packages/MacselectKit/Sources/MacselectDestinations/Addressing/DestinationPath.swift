import Foundation
import MacselectModel

/// Pure path rules for destination folders and image names.
enum DestinationPath {
    /// Suffix of an image while it is being transferred (concept §7.3 step 8).
    static let partialSuffix = ".partial"

    /// Splits a user-entered subfolder into components. Empty parts and `.` are ignored; `..` is refused so
    /// images can never land outside the chosen drive or share.
    static func components(ofSubfolder subfolder: String) throws(MacselectError) -> [String] {
        let parts = subfolder.split(separator: "/").map(String.init).filter { !$0.isEmpty && $0 != "." }
        if parts.contains("..") {
            throw .writeFailed(path: subfolder, detail: "The subfolder must stay inside the destination.")
        }
        return parts
    }

    /// `base` with `components` appended as folders.
    static func folder(_ base: URL, appending components: [String]) -> URL {
        components.reduce(base) { $0.appending(path: $1, directoryHint: .isDirectory) }
    }

    /// For paths below `/Volumes/<name>`, that volume's mount point; `nil` for paths on the startup volume.
    static func volumeMountPoint(of url: URL) -> URL? {
        let components = url.standardizedFileURL.pathComponents
        guard components.count >= 3, components[0] == "/", components[1] == "Volumes" else { return nil }
        return URL(filePath: "/Volumes/\(components[2])", directoryHint: .isDirectory)
    }

    /// Checks a final image name: one path component, not hidden-relative, not a `.partial` name.
    static func validateImageName(_ name: String) throws(MacselectError) {
        let invalid =
            name.isEmpty || name == "." || name == ".." || name.contains("/") || name.contains("\0")
            || name.lowercased().hasSuffix(partialSuffix)
        if invalid {
            throw .writeFailed(path: name, detail: "The image name is not a valid file name.")
        }
    }

    /// The standardized file path without a trailing slash (except for `/`), for comparisons.
    static func normalizedPath(_ url: URL) -> String {
        var path = url.standardizedFileURL.path(percentEncoded: false)
        while path.count > 1 && path.hasSuffix("/") { path.removeLast() }
        return path
    }

    /// Whether `url` lies directly inside `folder`.
    static func isDirectChild(_ url: URL, of folder: URL) -> Bool {
        normalizedPath(url.standardizedFileURL.deletingLastPathComponent()) == normalizedPath(folder)
    }
}
