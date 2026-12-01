import MacselectModel

/// Reasons a tree edit is refused. Mapped to `MacselectError` in one place so the mapping can follow a
/// later contract change without touching the editor.
enum TreeEditFailure: Equatable, Sendable {
    case nodeNotFound
    case parentNotFound
    case parentIsNotAFolder(name: String)
    case emptyName
    case duplicateNodeID(name: String)
    case moveIntoOwnDescendant(name: String)
    case folderHasNoSource(name: String)

    /// The model has no dedicated case for tree edits yet, so the refusal is reported as a failed write of
    /// the affected node. The English reason goes into the technical detail.
    var error: MacselectError {
        switch self {
        case .nodeNotFound:
            .writeFailed(path: "", detail: "The node no longer exists in the target tree.")
        case .parentNotFound:
            .writeFailed(path: "", detail: "The target folder no longer exists in the target tree.")
        case .parentIsNotAFolder(let name):
            .writeFailed(path: name, detail: "Only folders can contain other entries.")
        case .emptyName:
            .writeFailed(path: "", detail: "A name must not be empty.")
        case .duplicateNodeID(let name):
            .writeFailed(path: name, detail: "The node is already part of the target tree.")
        case .moveIntoOwnDescendant(let name):
            .writeFailed(path: name, detail: "A folder can't be moved into itself.")
        case .folderHasNoSource(let name):
            .writeFailed(path: name, detail: "Virtual folders have no source to reassign.")
        }
    }
}
