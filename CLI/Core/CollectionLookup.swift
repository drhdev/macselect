import Foundation
import MacselectModel

/// Why a collection named on the command line could not be found.
nonisolated enum CollectionLookupError: Error, Hashable, Sendable {
    case notFound(selector: String, available: [String])
    case ambiguous(selector: String, matches: [String])

    var message: String {
        switch self {
        case .notFound(let selector, _):
            "There is no collection called “\(selector)”."
        case .ambiguous(let selector, let matches):
            "“\(selector)” matches several collections: \(matches.joined(separator: ", "))."
        }
    }

    var hint: String {
        switch self {
        case .notFound(_, let available) where available.isEmpty:
            "Create a collection in macselect first."
        case .notFound(_, let available):
            "Available collections: \(available.joined(separator: ", "))."
        case .ambiguous:
            "Use the exact name or the collection’s ID from “macselect list”."
        }
    }
}

/// Finds the collection a user means: by ID, by exact name, or by name ignoring case and diacritics.
nonisolated enum CollectionLookup {
    static func find(
        _ selector: String, in collections: [BackupCollection]
    ) throws(CollectionLookupError) -> BackupCollection {
        let trimmed = selector.trimmingCharacters(in: .whitespacesAndNewlines)
        if let id = CollectionID(string: trimmed), let match = collections.first(where: { $0.id == id }) {
            return match
        }
        let exact = collections.filter { $0.name == trimmed }
        if exact.count == 1, let match = exact.first { return match }
        let loose = collections.filter {
            $0.name.compare(trimmed, options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive])
                == .orderedSame
        }
        let candidates = exact.isEmpty ? loose : exact
        switch candidates.count {
        case 1:
            return candidates[0]
        case 0:
            throw .notFound(selector: trimmed, available: collections.map(\.name).sorted())
        default:
            throw .ambiguous(selector: trimmed, matches: candidates.map { "\($0.name) (\($0.id))" })
        }
    }
}
