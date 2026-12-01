import MacselectModel
import MacselectPorts
import MacselectTestSupport
import SwiftUI

/// A node of the target tree with its children. Folders are disclosure groups whose expansion is kept in
/// `EditorModel.expandedFolderIDs`; every row can be dragged and accepts drops.
struct TargetOutlineNode: View {
    let node: TreeNode
    let index: TargetNodeIndex

    @Environment(EditorModel.self) private var editor

    var body: some View {
        if let children = node.children {
            DisclosureGroup(isExpanded: isExpanded) {
                ForEach(children) { child in
                    TargetOutlineNode(node: child, index: index)
                }
            } label: {
                row
            }
        } else {
            row
        }
    }

    private var row: some View {
        TargetNodeRow(
            node: node, summary: index[node.id], isRenaming: editor.renamingNodeID == node.id,
            isHighlighted: editor.highlightedNodeIDs.contains(node.id)
        )
        .draggable(TargetDropItem.node(node.id))
        .modifier(TargetDropTarget(placement: .onto(node.id)))
    }

    private var isExpanded: Binding<Bool> {
        let id = node.id
        let editor = editor
        return Binding {
            editor.expandedFolderIDs.contains(id)
        } set: { expanded in
            if expanded {
                editor.expandedFolderIDs.insert(id)
            } else {
                editor.expandedFolderIDs.remove(id)
            }
        }
    }
}

/// Makes a view accept drops for the target tree and shows when it is targeted.
struct TargetDropTarget: ViewModifier {
    enum Placement: Hashable {
        /// The image root.
        case root
        /// Into a folder, or before an item or rule.
        case onto(NodeID)
    }

    let placement: Placement

    @Environment(EditorModel.self) private var editor
    @Environment(AppModel.self) private var appModel
    @Environment(\.services) private var services
    @State private var isTargeted = false

    func body(content: Content) -> some View {
        content
            .overlay {
                if isTargeted {
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(Color.accentColor, lineWidth: 2)
                        .accessibilityHidden(true)
                }
            }
            .dropDestination(for: TargetDropItem.self) { items, _ in
                drop(items)
                return true
            } isTargeted: { targeted in
                isTargeted = targeted
            }
    }

    private func drop(_ items: [TargetDropItem]) {
        let position =
            switch placement {
            case .root: TreePosition.root
            case .onto(let id): editor.dropPosition(onto: id)
            }
        let editor = editor
        let appModel = appModel
        let services = services
        let creatingRules = OptionKeyState.isPressed
        editor.activatePane(.target)
        Task {
            do throws(MacselectError) {
                try await editor.handleTargetDrop(
                    items, at: position, services: services, creatingRules: creatingRules)
            } catch {
                appModel.presentedError = error
            }
        }
    }
}

#Preview {
    let editor = EditorModel.targetPreview()
    List {
        ForEach(editor.targetTree) { node in
            TargetOutlineNode(node: node, index: TargetNodeIndex())
        }
    }
    .targetPreviewEnvironment(editor)
    .frame(width: 400, height: 240)
}
