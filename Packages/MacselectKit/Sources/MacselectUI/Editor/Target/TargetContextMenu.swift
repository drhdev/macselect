import MacselectModel
import SwiftUI

/// Context menu for the clicked rows of the target tree. Acts on `ids`, which become the selection first.
struct TargetContextMenu: View {
    let ids: Set<NodeID>
    let index: TargetNodeIndex

    @Environment(EditorModel.self) private var editor
    @Environment(AppModel.self) private var appModel
    @Environment(\.services) private var services

    var body: some View {
        if let id = singleID {
            Button {
                select()
                editor.beginRenamingSelection()
            } label: {
                Text("Rename", bundle: .module)
            }
            if !isFolder(id) {
                Button {
                    select()
                    editor.showTargetSelectionInSource(home: services.paths.userHome)
                } label: {
                    Text("Show in Source", bundle: .module)
                }
                Button {
                    editor.beginReassigning(id)
                } label: {
                    Text("Reassign…", bundle: .module)
                }
            }
            if let conflict = index[id].conflict, conflict.nodeIDs.dropFirst().contains(id) {
                Button {
                    perform { () throws(MacselectError) in
                        try editor.applySuggestedName(of: conflict, using: services.treeEditor)
                    }
                } label: {
                    Text("Rename to “\(conflict.suggestedName)”", bundle: .module)
                }
            }
            Divider()
        }
        Button {
            select()
            perform { () throws(MacselectError) in try editor.createTargetFolder(using: services.treeEditor) }
        } label: {
            Text("New Folder", bundle: .module)
        }
        if !ids.isEmpty {
            Divider()
            Button(role: .destructive) {
                select()
                editor.removeSelectedTargetNodes(using: services.treeEditor)
            } label: {
                Text("Remove from Image", bundle: .module)
            }
        }
    }

    private var singleID: NodeID? {
        ids.count == 1 ? ids.first : nil
    }

    private func isFolder(_ id: NodeID) -> Bool {
        if case .folder = editor.targetNode(id) { return true }
        return false
    }

    private func select() {
        if !ids.isEmpty, editor.targetSelection != ids { editor.targetSelection = ids }
    }

    private func perform(_ edit: () throws(MacselectError) -> Void) {
        do {
            try edit()
        } catch {
            appModel.presentedError = error
        }
    }
}

#Preview {
    let editor = EditorModel.targetPreview(selectFirst: .item)
    Menu {
        TargetContextMenu(ids: editor.targetSelection, index: TargetNodeIndex())
    } label: {
        Text(verbatim: "Context Menu")
    }
    .targetPreviewEnvironment(editor)
    .padding()
}
