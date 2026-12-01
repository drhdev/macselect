import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport

@testable import MacselectUI

/// An editor on preview services with one collection open and a real undo manager.
@MainActor
struct TargetFixture {
    let editor: EditorModel
    let appModel: AppModel
    var services: ServiceContainer
    let undoManager: UndoManager

    static let home = URL(filePath: "/Users/preview", directoryHint: .isDirectory)

    init(_ collection: BackupCollection = SampleCollections.dotfiles, services: ServiceContainer? = nil) {
        let services = services ?? .preview(collections: [collection])
        self.services = services
        appModel = AppModel(services: services)
        appModel.replaceCollections([collection])
        appModel.selectedCollectionID = collection.id
        editor = EditorModel(sourceLocation: Self.home)
        editor.collection = collection
        undoManager = UndoManager()
        undoManager.groupsByEvent = false
        editor.undoManager = undoManager
    }

    var tree: [TreeNode] { editor.targetTree }

    /// Runs `action` inside its own undo group, like one user event.
    func step(_ action: () throws(MacselectError) -> Void) throws(MacselectError) {
        undoManager.beginUndoGrouping()
        defer { undoManager.endUndoGrouping() }
        try action()
    }

    /// Async variant of `step`.
    func step(_ action: () async throws(MacselectError) -> Void) async throws(MacselectError) {
        undoManager.beginUndoGrouping()
        defer { undoManager.endUndoGrouping() }
        try await action()
    }

    /// The first node of the given kind in tree order.
    func first(_ kind: Kind) -> TreeNode? {
        TargetTreeLookup.allNodes(in: tree).first { node in
            switch (kind, node) {
            case (.folder, .folder), (.item, .item), (.rule, .rule): true
            default: false
            }
        }
    }

    enum Kind {
        case folder
        case item
        case rule
    }

    /// Display names of the root nodes.
    var rootNames: [String] { tree.map(\.displayName) }
}
