import MacselectModel
import MacselectPorts
import MacselectTestSupport
import SwiftUI

/// The right pane of the editor: the contents of the image as a tree (concept §6.0). Docking point E10.
///
/// Edits go through `EditorModel+Target` (and with it through `TreeEditing` with undo). This view keeps the
/// working copy saved and resolved, and links the selection with the source pane.
struct TargetTreeView: View {
    @Environment(EditorModel.self) private var editor
    @Environment(AppModel.self) private var appModel
    @Environment(\.services) private var services
    /// Summary per node, rebuilt when the tree or the resolution changes, never in `body`.
    @State private var index = TargetNodeIndex()

    var body: some View {
        VStack(spacing: 0) {
            TargetPaneHeader()
            Divider()
            if let files = editor.unapprovedRootFiles, !files.isEmpty {
                RootApprovalBanner(files: files)
            }
            if let suggestion = editor.ruleSuggestion {
                RuleSuggestionBanner(suggestion: suggestion)
            }
            if let id = editor.reassigningNodeID, let node = editor.targetNode(id) {
                ReassignBanner(nodeName: node.displayName)
            }
            tree
            Divider()
            TargetFooterView(index: index)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Destination – contents of the image", bundle: .module))
        .paneActivityValue(.target)
        .onChange(of: editor.collection?.id) {
            editor.targetCollectionSelectionDidChange()
            editor.collectionDidChange(appModel: appModel, services: services)
        }
        // Only the tree matters for the preview; B4 writes `lastSourceLocation` on every navigation.
        .onChange(of: editor.collection?.tree, initial: true) {
            editor.collectionDidChange(appModel: appModel, services: services)
            rebuildIndex()
        }
        .onChange(of: editor.resolved) {
            rebuildIndex()
            editor.updateHighlightsForSourceSelection(home: services.paths.userHome)
        }
        .onChange(of: editor.targetSelection) {
            editor.updateHighlightsForTargetSelection(home: services.paths.userHome)
        }
        .onChange(of: editor.sourceSelection) {
            editor.updateHighlightsForSourceSelection(home: services.paths.userHome)
        }
    }

    // MARK: Tree

    private var tree: some View {
        @Bindable var editor = editor
        return List(selection: $editor.targetSelection) {
            Section {
                ForEach(editor.targetTree) { node in
                    TargetOutlineNode(node: node, index: index)
                }
            } header: {
                rootHeader
            }
        }
        .listStyle(.inset)
        .contextMenu(forSelectionType: NodeID.self) { ids in
            TargetContextMenu(ids: ids, index: index)
        } primaryAction: { ids in
            guard ids.count == 1 else { return }
            editor.targetSelection = ids
            editor.beginRenamingSelection()
        }
        .onDeleteCommand {
            editor.removeSelectedTargetNodes(using: services.treeEditor)
        }
        .paneFocus(.target)
        .onKeyPress(.return) {
            guard editor.renamingNodeID == nil, editor.selectedTargetNode != nil else { return .ignored }
            editor.beginRenamingSelection()
            return .handled
        }
        .overlay {
            if editor.targetTree.isEmpty { emptyState }
        }
        .modifier(TargetDropTarget(placement: .root))
        .accessibilityLabel(Text("Image Contents", bundle: .module))
    }

    private var rootHeader: some View {
        Label {
            Text(editor.collection?.name ?? "")
        } icon: {
            Image(systemName: "opticaldisc")
        }
        .font(.headline)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .modifier(TargetDropTarget(placement: .root))
        .accessibilityLabel(Text("Image root", bundle: .module))
        .accessibilityValue(Text(editor.collection?.name ?? ""))
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label {
                Text("The Image Is Empty", bundle: .module)
            } icon: {
                Image(systemName: "tray.and.arrow.down")
            }
        } description: {
            Text("Drag files and folders here from the left, or press ⌘→ to add the selection.", bundle: .module)
        }
        .allowsHitTesting(false)
    }

    private func rebuildIndex() {
        let current = editor.resolved?.collectionID == editor.collection?.id ? editor.resolved : nil
        let conflicts = editor.collection.map { services.treeEditor.conflicts(in: $0.tree, layout: $0.layout) } ?? []
        let newIndex = TargetNodeIndex(resolved: current, treeConflicts: conflicts)
        if newIndex != index { index = newIndex }
    }
}

#Preview("Dotfiles") {
    TargetTreeView()
        .targetPreviewEnvironment(.targetPreview(selectFirst: .item))
        .frame(width: 420, height: 420)
}

#Preview("Rule suggestion, dark") {
    let editor = EditorModel.targetPreview(SampleCollections.enpass)
    editor.ruleSuggestion = EditorModel.previewRuleSuggestion
    return TargetTreeView()
        .targetPreviewEnvironment(editor)
        .frame(width: 420, height: 420)
        .preferredColorScheme(.dark)
}

#Preview("Root file notice, active") {
    let editor = EditorModel.targetPreview()
    editor.unapprovedRootFiles = [URL(filePath: "/etc/hosts")]
    editor.activePane = .target
    return TargetTreeView()
        .targetPreviewEnvironment(editor)
        .frame(width: 420, height: 460)
}

#Preview("Empty") {
    TargetTreeView()
        .targetPreviewEnvironment(.targetPreview(BackupCollection(name: "New Collection")))
        .frame(width: 420, height: 320)
}
