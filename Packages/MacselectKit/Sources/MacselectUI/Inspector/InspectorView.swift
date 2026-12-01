import MacselectModel
import MacselectPorts
import MacselectTestSupport
import SwiftUI

/// Details of the entry selected in the target tree (concept §6.0): origin, size, last modification,
/// exclude patterns for folders and the rule sentence for rules. Docking point E10, shown via `.inspector`.
struct InspectorView: View {
    @Environment(EditorModel.self) private var editor
    @Environment(AppModel.self) private var appModel
    @Environment(\.services) private var services
    /// Summary per node, rebuilt only when the resolution changes.
    @State private var index = TargetNodeIndex()

    var body: some View {
        content
            .inspectorColumnWidth(min: 240, ideal: 300, max: 440)
            .onChange(of: editor.resolved, initial: true) {
                let newIndex = TargetNodeIndex(resolved: editor.resolved)
                if newIndex != index { index = newIndex }
            }
    }

    @ViewBuilder private var content: some View {
        if let node = editor.selectedTargetNode {
            Form {
                switch node {
                case .folder(let folder):
                    folderSection(folder)
                case .item(let item):
                    NodeDetailsSection(node: node, originPath: item.source.path, summary: index[item.id])
                    if index[item.id].isDirectory || !item.exclude.isEmpty {
                        Section {
                            ExcludePatternEditor(patterns: item.exclude) { patterns in
                                var updated = item
                                updated.exclude = patterns
                                replace(.item(updated))
                            }
                        } header: {
                            Text("Exclude from This Folder", bundle: .module)
                        }
                    }
                case .rule(let rule):
                    Section {
                        RuleSentenceEditor(node: rule)
                    } header: {
                        Text("Rule", bundle: .module)
                    }
                    resultSection(index[rule.id])
                    NodeDetailsSection(node: node, originPath: rule.rule.source.path, summary: index[rule.id])
                    Section {
                        ExcludePatternEditor(patterns: rule.rule.exclude) { patterns in
                            var updated = rule
                            updated.rule.exclude = patterns
                            replace(.rule(updated))
                        }
                    } header: {
                        Text("Exclude", bundle: .module)
                    } footer: {
                        Text("Applies to subfolders when they are included.", bundle: .module)
                    }
                }
            }
            .formStyle(.grouped)
            .id(node.id)
        } else if editor.targetSelection.count > 1 {
            ContentUnavailableView {
                Label {
                    Text("^[\(editor.targetSelection.count) entry](inflect: true) selected", bundle: .module)
                } icon: {
                    Image(systemName: "square.stack")
                }
            }
        } else {
            ContentUnavailableView {
                Label {
                    Text("No Selection", bundle: .module)
                } icon: {
                    Image(systemName: "info.circle")
                }
            } description: {
                Text("Select an entry in the image to see its details.", bundle: .module)
            }
        }
    }

    private func folderSection(_ folder: FolderNode) -> some View {
        Section {
            LabeledContent {
                Text("^[\(folder.children.count) entry](inflect: true)", bundle: .module)
            } label: {
                Text("Contents", bundle: .module)
            }
            Text("This folder exists only inside the image.", bundle: .module)
                .font(.callout)
                .foregroundStyle(.secondary)
        } header: {
            Text(verbatim: folder.name)
        }
    }

    private func resultSection(_ summary: TargetNodeSummary) -> some View {
        Section {
            if summary.resultNames.isEmpty {
                Text("No file matches right now.", bundle: .module)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(summary.resultNames.prefix(20), id: \.self) { name in
                    Label {
                        Text(verbatim: name)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    } icon: {
                        Image(systemName: "doc")
                            .accessibilityHidden(true)
                    }
                }
            }
        } header: {
            Text("Current Result", bundle: .module)
        }
    }

    private func replace(_ node: TreeNode) {
        do {
            try editor.replaceTargetNode(node, using: services.treeEditor)
        } catch {
            appModel.presentedError = error
        }
    }
}

#Preview("Rule") {
    InspectorView()
        .targetPreviewEnvironment(.targetPreview(SampleCollections.enpass, selectFirst: .rule))
        .frame(width: 320, height: 560)
}

#Preview("Folder item, dark") {
    InspectorView()
        .targetPreviewEnvironment(.targetPreview(selectFirst: .item))
        .frame(width: 320, height: 480)
        .preferredColorScheme(.dark)
}

#Preview("No selection") {
    InspectorView()
        .targetPreviewEnvironment(.targetPreview())
        .frame(width: 320, height: 320)
}
