import Foundation
import MacselectPorts

/// The last line of defence before retention deletes anything at a destination (E21).
///
/// A file may only be deleted when it lies directly in the session folder, is not an unfinished `.partial`
/// transfer, was reported as a macselect image and still carries `ImageMarker.attributeName` on disk.
enum RetentionGuard {
    /// Whether the planner's choice is acceptable before looking at the disk.
    static func isCandidate(_ file: DestinationFile, in folder: URL) -> Bool {
        file.isMacselectImage
            && file.url.lastPathComponent == file.name
            && !file.name.lowercased().hasSuffix(DestinationPath.partialSuffix)
            && DestinationPath.isDirectChild(file.url, of: folder)
    }

    /// Splits `files` into those that pass `isCandidate` and those that are refused.
    static func partition(_ files: [DestinationFile], in folder: URL) -> (
        candidates: [DestinationFile], refused: [DestinationFile]
    ) {
        var candidates: [DestinationFile] = []
        var refused: [DestinationFile] = []
        for file in files {
            if isCandidate(file, in: folder) { candidates.append(file) } else { refused.append(file) }
        }
        return (candidates, refused)
    }
}
