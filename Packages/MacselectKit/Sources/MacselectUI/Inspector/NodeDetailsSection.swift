import Foundation
import MacselectModel
import SwiftUI

/// Origin, status, size and last modification of an item or rule, from the latest resolution.
struct NodeDetailsSection: View {
    let node: TreeNode
    let originPath: String
    let summary: TargetNodeSummary

    @Environment(AppModel.self) private var appModel
    @Environment(EditorModel.self) private var editor
    @Environment(\.services) private var services

    var body: some View {
        Section {
            LabeledContent {
                Text(verbatim: originPath)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            } label: {
                Text("Origin", bundle: .module)
            }
            LabeledContent {
                if let status = summary.status {
                    StatusBadge(status.level, text: status.label)
                } else {
                    Text("Not checked yet", bundle: .module)
                        .foregroundStyle(.secondary)
                }
            } label: {
                Text("Status", bundle: .module)
            }
            if let movedPath = summary.movedPath {
                LabeledContent {
                    Text(verbatim: movedPath)
                        .lineLimit(2)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                } label: {
                    Text("Moved to", bundle: .module)
                }
            }
            if summary.status != nil {
                LabeledContent {
                    Text(summary.totalBytes.formatted(.byteCount(style: .file)))
                } label: {
                    Text("Size", bundle: .module)
                }
                if summary.isDirectory || summary.fileCount != 1 {
                    LabeledContent {
                        Text("^[\(summary.fileCount) file](inflect: true)", bundle: .module)
                    } label: {
                        Text("Contents", bundle: .module)
                    }
                }
                if let date = summary.latestModification {
                    LabeledContent {
                        Text(date.formatted(date: .abbreviated, time: .shortened))
                    } label: {
                        Text("Last modified", bundle: .module)
                    }
                }
            }
            HStack {
                Button {
                    editor.targetSelection = [node.id]
                    editor.showTargetSelectionInSource(home: services.paths.userHome)
                } label: {
                    Text("Show in Source", bundle: .module)
                }
                if summary.status == .missing {
                    Button {
                        editor.beginReassigning(node.id)
                    } label: {
                        Text("Reassign…", bundle: .module)
                    }
                }
                if let url = summary.acceptableMove {
                    Button {
                        acceptMove(to: url)
                    } label: {
                        Text("Accept New Location", bundle: .module)
                    }
                    .help(Text("Store the place the item was moved to as its source.", bundle: .module))
                }
            }
        } header: {
            Text(verbatim: node.displayName)
        }
    }

    private func acceptMove(to url: URL) {
        let id = node.id
        Task {
            do throws(MacselectError) {
                try await editor.acceptMovedSource(of: id, at: url, services: services)
            } catch {
                appModel.presentedError = error
            }
        }
    }
}

#Preview {
    let editor = EditorModel.targetPreview(selectFirst: .item)
    if let node = editor.selectedTargetNode {
        Form {
            NodeDetailsSection(
                node: node, originPath: "~/.zshrc",
                summary: TargetNodeSummary(
                    status: .ok, fileCount: 1, totalBytes: 4_096, latestModification: .now))
        }
        .formStyle(.grouped)
        .targetPreviewEnvironment(editor)
        .frame(width: 300, height: 300)
    }
}
