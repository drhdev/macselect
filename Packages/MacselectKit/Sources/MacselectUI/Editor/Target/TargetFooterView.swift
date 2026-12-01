import MacselectModel
import SwiftUI

/// Bottom bar of the target pane: "+ Folder" (⌘⇧N), "→ Add" (⌘→), "Show in Source" (⌘←) and the live
/// total of files, size and warnings.
struct TargetFooterView: View {
    let index: TargetNodeIndex

    @Environment(EditorModel.self) private var editor
    @Environment(AppModel.self) private var appModel
    @Environment(\.services) private var services

    var body: some View {
        HStack(spacing: Spacing.small) {
            Button {
                createFolder()
            } label: {
                Label {
                    Text("Folder", bundle: .module)
                } icon: {
                    Image(systemName: "folder.badge.plus")
                }
            }
            .keyboardShortcut("n", modifiers: [.command, .shift])
            .help(Text("New Folder (⇧⌘N)", bundle: .module))
            .accessibilityLabel(Text("New Folder", bundle: .module))

            Button {
                addSelectedSources()
            } label: {
                Label {
                    Text("Add", bundle: .module)
                } icon: {
                    Image(systemName: "arrow.right")
                }
            }
            .keyboardShortcut(.rightArrow, modifiers: .command)
            .disabled(editor.sourceSelection.isEmpty || isEditingText)
            .help(Text("Add the selection on the left (⌘→)", bundle: .module))

            Button {
                editor.showTargetSelectionInSource(home: services.paths.userHome)
            } label: {
                Label {
                    Text("Show in Source", bundle: .module)
                } icon: {
                    Image(systemName: "arrow.left")
                }
                .labelStyle(.iconOnly)
            }
            .keyboardShortcut(.leftArrow, modifiers: .command)
            .disabled(!editor.canShowTargetSelectionInSource || isEditingText)
            .help(Text("Show in Source (⌘←)", bundle: .module))

            Spacer(minLength: Spacing.small)

            if editor.isResolving {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel(Text("Updating preview", bundle: .module))
            }
            totals
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, Spacing.medium)
        .padding(.vertical, Spacing.small)
    }

    private var isEditingText: Bool { editor.renamingNodeID != nil }

    @ViewBuilder private var totals: some View {
        if index.isResolved {
            HStack(spacing: Spacing.extraSmall) {
                Text("^[\(index.fileCount) file](inflect: true)", bundle: .module)
                Text(verbatim: "·")
                    .accessibilityHidden(true)
                Text(index.totalBytes.formatted(.byteCount(style: .file)))
                if index.warningCount > 0 {
                    Text(verbatim: "·")
                        .accessibilityHidden(true)
                    StatusBadge(
                        .warning,
                        text: LocalizedStringResource(
                            "^[\(index.warningCount) warning](inflect: true)", bundle: .macselectUI))
                }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .monospacedDigit()
            .accessibilityElement(children: .combine)
        }
    }

    private func createFolder() {
        do {
            try editor.createTargetFolder(using: services.treeEditor)
        } catch {
            appModel.presentedError = error
        }
    }

    private func addSelectedSources() {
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
}

#Preview {
    let collection = ServiceContainer.preview.paths.userHome
    let editor = EditorModel.targetPreview()
    TargetFooterView(
        index: TargetNodeIndex(
            resolved: ResolvedCollection(
                collectionID: editor.collection?.id ?? CollectionID(), resolvedAt: .now,
                entries: [
                    ResolvedEntry(
                        nodeID: NodeID(), sourceURL: collection.appending(path: ".zshrc"), targetPath: ".zshrc",
                        isDirectory: false, size: 3_400_000, modificationDate: nil, status: .ok)
                ],
                issues: [NodeIssue(nodeID: NodeID(), status: .missing, path: "~/.gitconfig")]))
    )
    .targetPreviewEnvironment(editor)
    .frame(width: 480)
}
