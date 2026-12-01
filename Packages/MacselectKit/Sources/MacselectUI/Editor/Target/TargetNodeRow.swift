import MacselectModel
import MacselectTestSupport
import SwiftUI

/// One row of the target tree: symbol, name (editable inline), origin, rule result, status and conflict hint.
/// Gets everything it shows as values, so a change in one row does not redraw the others (CLAUDE.md 3a).
struct TargetNodeRow: View {
    let node: TreeNode
    let summary: TargetNodeSummary
    let isRenaming: Bool
    let isHighlighted: Bool

    @Environment(EditorModel.self) private var editor
    @Environment(AppModel.self) private var appModel
    @Environment(\.services) private var services
    @State private var draft = ""
    @FocusState private var isNameFocused: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
            Image(systemName: symbolName)
                .foregroundStyle(symbolStyle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                name
                details
            }
            Spacer(minLength: Spacing.small)
            trailing
        }
        .padding(.vertical, 2)
        .padding(.horizontal, Spacing.extraSmall)
        .background {
            if isHighlighted {
                RoundedRectangle(cornerRadius: 4).fill(Color.accentColor.opacity(0.15))
            }
        }
        .accessibilityElement(children: isRenaming ? .contain : .combine)
        .accessibilityValue(accessibilityValue)
        .accessibilityActions { accessibilityActions }
    }

    // MARK: Name

    @ViewBuilder private var name: some View {
        if isRenaming {
            TextField(text: $draft) {
                Text("Name", bundle: .module)
            }
            .editsText()
            .textFieldStyle(.roundedBorder)
            .focused($isNameFocused)
            .onAppear {
                draft = node.displayName
                isNameFocused = true
            }
            .onSubmit(commitRename)
            .onExitCommand { editor.renamingNodeID = nil }
            .onChange(of: isNameFocused) { _, focused in
                if !focused { commitRename() }
            }
        } else {
            Text(node.displayName)
                .lineLimit(1)
                .foregroundStyle(summary.status == .missing ? AnyShapeStyle(.orange) : AnyShapeStyle(.primary))
        }
    }

    private func commitRename() {
        guard editor.renamingNodeID == node.id else { return }
        do {
            try editor.renameTargetNode(node.id, to: draft, using: services.treeEditor)
        } catch {
            appModel.presentedError = error
        }
    }

    // MARK: Details

    @ViewBuilder private var details: some View {
        switch node {
        case .folder(let folder):
            if folder.children.isEmpty {
                Text("(empty)", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        case .item(let item):
            OriginLine(path: item.source.path)
        case .rule(let rule):
            OriginLine(path: rule.rule.source.path)
            if let first = summary.resultNames.first {
                resultLine(first: first, more: summary.resultNames.count - 1)
            }
        }
        if let conflict = summary.conflict {
            conflictHint(conflict)
        }
    }

    private func resultLine(first: String, more: Int) -> some View {
        Group {
            if more > 0 {
                Text("→ \(first) (+\(more))", bundle: .module)
            } else {
                Text("→ \(first)", bundle: .module)
            }
        }
        .font(.caption)
        .lineLimit(1)
        .truncationMode(.middle)
    }

    private func conflictHint(_ conflict: PathConflict) -> some View {
        HStack(spacing: Spacing.extraSmall) {
            StatusBadge(.warning, text: LocalizedStringResource("Name used twice", bundle: .macselectUI))
            if canApplySuggestion(of: conflict) {
                Button {
                    applySuggestion(of: conflict)
                } label: {
                    Text("Rename to “\(conflict.suggestedName)”", bundle: .module)
                }
                .buttonStyle(.link)
            }
        }
        .font(.caption)
    }

    private func canApplySuggestion(of conflict: PathConflict) -> Bool {
        if case .rule = node { return false }
        return conflict.nodeIDs.dropFirst().contains(node.id)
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

    private func applySuggestion(of conflict: PathConflict) {
        do {
            try editor.applySuggestedName(of: conflict, using: services.treeEditor)
        } catch {
            appModel.presentedError = error
        }
    }

    // MARK: Status

    @ViewBuilder private var trailing: some View {
        if summary.status == .missing, node.children == nil {
            Button {
                editor.beginReassigning(node.id)
            } label: {
                Text("Reassign…", bundle: .module)
            }
            .controlSize(.small)
        }
        if let url = summary.acceptableMove {
            Button {
                acceptMove(to: url)
            } label: {
                Text("Accept", bundle: .module)
            }
            .controlSize(.small)
            .help(Text("Store the place the item was moved to as its source.", bundle: .module))
        }
        if let status = summary.status {
            StatusBadge(status.level, text: status.label, showsText: status != .ok)
                .font(.caption)
        }
    }

    private var symbolName: String {
        switch node {
        case .folder: "folder"
        case .item: summary.isDirectory ? "folder.badge.gearshape" : "doc"
        case .rule: "sparkles"
        }
    }

    private var symbolStyle: AnyShapeStyle {
        switch node {
        case .folder: AnyShapeStyle(.tint)
        case .item: AnyShapeStyle(.secondary)
        case .rule: AnyShapeStyle(.purple)
        }
    }

    // MARK: Accessibility

    private var accessibilityValue: Text {
        var parts: [String] = []
        switch node {
        case .folder: parts.append(String(localized: "Folder", bundle: .module))
        case .item: break
        case .rule: parts.append(String(localized: "Rule", bundle: .module))
        }
        if isHighlighted { parts.append(String(localized: "Selected in source", bundle: .module)) }
        return Text(verbatim: parts.joined(separator: ", "))
    }

    @ViewBuilder private var accessibilityActions: some View {
        Button {
            editor.targetSelection = [node.id]
            editor.beginRenamingSelection()
        } label: {
            Text("Rename", bundle: .module)
        }
        if summary.status == .missing, node.children == nil {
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
        }
        if let conflict = summary.conflict, canApplySuggestion(of: conflict) {
            Button {
                applySuggestion(of: conflict)
            } label: {
                Text("Rename to “\(conflict.suggestedName)”", bundle: .module)
            }
        }
    }
}

#Preview {
    let editor = EditorModel.targetPreview(SampleCollections.enpass)
    List {
        ForEach(editor.targetTree) { node in
            TargetNodeRow(
                node: node,
                summary: TargetNodeSummary(
                    status: .missing, resultNames: ["Vault_2026-11-30.enpassbackup", "Vault_2026-11-29.enpassbackup"]),
                isRenaming: false, isHighlighted: true)
        }
    }
    .targetPreviewEnvironment(editor)
    .frame(width: 420, height: 200)
}
