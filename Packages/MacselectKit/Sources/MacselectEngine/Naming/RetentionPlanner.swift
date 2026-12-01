import Foundation
import MacselectModel
import MacselectPorts

/// Decides which older images to delete at a destination after a run (concept §4.5, §7.3 step 9).
///
/// Safety first: a file is only ever a candidate when
/// - the destination marked it as created by macselect (`isMacselectImage`: marker attribute set and name
///   matching the collection's template, see `FileNameRendering.matches`),
/// - it has the same extension as the new file (so a sparse bundle never deletes snapshots and vice versa),
/// - it is not the new file itself and not an unfinished `.partial` transfer.
public struct RetentionPlanner: RetentionPlanning {
    static let partialSuffix = ".partial"

    public init() {}

    /// The files to delete, oldest first. The new file always counts as the newest kept image, so
    /// `keepLast(n)` keeps it plus the `n - 1` newest others; values below 1 behave like 1.
    /// Files without a creation date count as the oldest.
    public func filesToDelete(existing: [DestinationFile], newFile: String, retention: Retention)
        -> [DestinationFile]
    {
        let keptOthers: Int
        switch retention {
        case .keepAll: return []
        case .keepOnlyLatest: keptOthers = 0
        case .keepLast(let count): keptOthers = max(count, 1) - 1
        }
        let newExtension = Self.fileExtension(of: newFile)
        let candidates = existing.filter { file in
            file.isMacselectImage
                && file.name.compare(newFile, options: [.caseInsensitive]) != .orderedSame
                && !file.name.lowercased().hasSuffix(Self.partialSuffix)
                && Self.fileExtension(of: file.name) == newExtension
        }
        let newestFirst = candidates.sorted(by: Self.isNewer)
        return Array(newestFirst.dropFirst(keptOthers).reversed())
    }

    // MARK: - Helpers

    private static func isNewer(_ lhs: DestinationFile, than rhs: DestinationFile) -> Bool {
        switch (lhs.creationDate, rhs.creationDate) {
        case (.some(let left), .some(let right)) where left != right: left > right
        case (.some, .none): true
        case (.none, .some): false
        default: lhs.name.localizedStandardCompare(rhs.name) == .orderedDescending
        }
    }

    private static func fileExtension(of name: String) -> String {
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return "" }
        return name[dot...].lowercased()
    }
}
