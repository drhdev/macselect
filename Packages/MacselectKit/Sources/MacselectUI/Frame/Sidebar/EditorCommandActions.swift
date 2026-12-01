import Foundation
import MacselectModel
import SwiftUI

/// The editor commands of the menu bar (concept §6.2: "every action also via shortcut, shortcuts are shown in
/// the menus"): when each one applies and what it does. The behavior itself lives in `EditorModel`; this type
/// only decides availability and forwards, so `MacselectCommands` stays declarative and testable.
struct EditorCommandActions {
    let editor: EditorModel
    let appModel: AppModel

    private var services: ServiceContainer { appModel.services }
    private var home: URL { services.paths.userHome }

    /// A collection is open, so both panes are visible.
    var hasCollection: Bool { editor.collection != nil }

    /// Inline renaming in the tree owns the keyboard; arrow shortcuts must not steal ⌘← / ⌘→ from it.
    private var isEditingText: Bool { editor.renamingNodeID != nil }

    // MARK: Target pane

    /// New Folder (⇧⌘N).
    var canCreateFolder: Bool { hasCollection && !isEditingText }

    func createFolder() {
        do {
            try editor.createTargetFolder(using: services.treeEditor)
            editor.activePane = .target
        } catch {
            appModel.presentedError = error
        }
    }

    /// Rename: exactly one node is selected in the tree.
    var canRename: Bool { hasCollection && editor.selectedTargetNode != nil && !isEditingText }

    func rename() {
        editor.activePane = .target
        editor.beginRenamingSelection()
    }

    /// Reassign…: one item or rule is selected (folders have no source).
    var canReassign: Bool {
        guard hasCollection, !isEditingText, let node = editor.selectedTargetNode else { return false }
        if case .folder = node { return false }
        return true
    }

    func reassign() {
        guard let node = editor.selectedTargetNode else { return }
        editor.beginReassigning(node.id)
    }

    /// Add to Collection (⌘→): something is selected on the left.
    var canAddSelection: Bool { hasCollection && !editor.sourceSelection.isEmpty && !isEditingText }

    func addSelection() {
        let editor = editor
        let appModel = appModel
        let services = services
        Task {
            do throws(MacselectError) {
                try await editor.addSelectedSources(services: services)
            } catch {
                appModel.presentedError = error
            }
        }
    }

    // MARK: Linking the panes

    /// Show in Source (⌘←): an item or rule is selected on the right.
    var canShowInSource: Bool { hasCollection && editor.canShowTargetSelectionInSource && !isEditingText }

    func showInSource() {
        editor.showTargetSelectionInSource(home: home)
        editor.activePane = .source
    }

    /// Show in Target (⌥⌘→): what is selected on the left is already in the collection. The tree view keeps
    /// `highlightedNodeIDs` in step with the source selection.
    var canShowInTarget: Bool {
        hasCollection && !editor.sourceSelection.isEmpty && !editor.highlightedNodeIDs.isEmpty && !isEditingText
    }

    func showInTarget() {
        let tree = editor.targetTree
        let ids = editor.highlightedNodeIDs
        var expanded = editor.expandedFolderIDs
        for id in ids {
            var parent = TargetTreeLookup.location(of: id, in: tree)?.parent
            while let folder = parent {
                expanded.insert(folder)
                parent = TargetTreeLookup.location(of: folder, in: tree)?.parent
            }
        }
        if expanded != editor.expandedFolderIDs { editor.expandedFolderIDs = expanded }
        editor.targetSelection = ids
        editor.activePane = .target
    }

    // MARK: Source pane

    /// Back (⌘[), Forward (⌘]) and Enclosing Folder (⌘↑).
    var canGoBack: Bool { hasCollection && editor.canGoBackInSource }
    var canGoForward: Bool { hasCollection && editor.canGoForwardInSource }
    var canGoToEnclosingFolder: Bool { hasCollection && SourcePath.parent(of: editor.sourceLocation) != nil }

    /// Go to Folder… (⇧⌘G), Show Hidden Files (⇧⌘.) and New Tab (⌘T) work whenever the source pane is visible.
    var canUseSourcePane: Bool { hasCollection }

    func goToFolder() {
        editor.activePane = .source
        editor.isGoToFolderPresented = true
    }

    func newTab() {
        editor.activePane = .source
        editor.openSourceTab()
    }

    // MARK: Quick Look

    /// Quick Look (⌘Y): the source pane publishes its preview binding and something is selected there.
    func canQuickLook(_ preview: Binding<URL?>?) -> Bool {
        hasCollection && preview != nil && (preview?.wrappedValue != nil || !editor.selectedSourceItems.isEmpty)
    }

    /// Opens Quick Look for the first selected source item, or closes it when it is open.
    func toggleQuickLook(_ preview: Binding<URL?>?) {
        guard let preview else { return }
        preview.wrappedValue = preview.wrappedValue == nil ? editor.selectedSourceItems.first?.url : nil
    }
}

// MARK: - Focused values

extension FocusedValues {
    /// The Quick Look item of the focused source pane. The source browser publishes its `quickLookURL`
    /// binding here, so ⌘Y in the menu toggles the same preview as the space bar.
    @Entry var sourceQuickLookURL: Binding<URL?>?
}
