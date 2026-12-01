import MacselectModel

/// Reasons a tree edit is refused. Mapped to `MacselectError.invalidTreeEdit(reason:)` in one place.
enum TreeEditFailure: Equatable, Sendable {
    case nodeNotFound
    case parentNotFound
    case parentIsNotAFolder(name: String)
    case emptyName
    case duplicateNodeID(name: String)
    case moveIntoOwnDescendant(name: String)
    case folderHasNoSource(name: String)

    /// The refusal as a domain error. The engine has no string catalog, so the reason is English and names
    /// the affected node.
    var error: MacselectError {
        .invalidTreeEdit(reason: reason)
    }

    var reason: String {
        switch self {
        case .nodeNotFound: "The entry no longer exists in the target tree."
        case .parentNotFound: "The target folder no longer exists in the target tree."
        case .parentIsNotAFolder(let name): "“\(name)” is not a folder and can’t contain other entries."
        case .emptyName: "A name must not be empty."
        case .duplicateNodeID(let name): "“\(name)” is already part of the target tree."
        case .moveIntoOwnDescendant(let name): "The folder “\(name)” can’t be moved into itself."
        case .folderHasNoSource(let name): "The virtual folder “\(name)” has no source to reassign."
        }
    }
}
