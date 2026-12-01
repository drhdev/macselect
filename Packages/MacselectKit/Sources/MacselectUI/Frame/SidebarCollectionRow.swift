import MacselectModel
import MacselectTestSupport
import SwiftUI

/// One collection in the sidebar: symbol in its color, name and status of the last or current run.
/// Reads only its own `RunState`, so progress of one run does not redraw the other rows.
struct SidebarCollectionRow: View {
    let collection: BackupCollection
    let runState: RunState
    let isRenaming: Bool
    /// Whether files are being dragged over the row; it is outlined in the accent color.
    var isDropTarget = false
    let onRename: (String?) -> Void

    @State private var draft = ""
    @FocusState private var isFieldFocused: Bool

    var body: some View {
        HStack(spacing: Spacing.small) {
            Label {
                if isRenaming {
                    TextField(text: $draft) {
                        Text("Collection name", bundle: .module)
                    }
                    .editsText()
                    .focused($isFieldFocused)
                    .onSubmit { onRename(draft) }
                    .onExitCommand { onRename(nil) }
                    .onAppear {
                        draft = collection.name
                        isFieldFocused = true
                    }
                    .onChange(of: isFieldFocused) { _, focused in
                        if !focused { onRename(draft) }
                    }
                } else {
                    Text(collection.name)
                        .lineLimit(1)
                }
            } icon: {
                CollectionIcon(collection)
            }
            Spacer(minLength: 0)
            status
        }
        .overlay {
            if isDropTarget {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(Color.accentColor, lineWidth: 2)
                    .padding(-Spacing.extraSmall)
            }
        }
        .accessibilityElement(children: isRenaming ? .contain : .combine)
        .accessibilityValue(accessibilityStatus)
    }

    @ViewBuilder private var status: some View {
        if runState.isRunning {
            ProgressView(value: runState.progress?.fractionCompleted ?? 0)
                .progressViewStyle(.circular)
                .controlSize(.small)
                .accessibilityHidden(true)
        } else if let outcome = runState.lastRecord?.outcome, outcome != .succeeded {
            // Only deviations are shown; a quiet sidebar means everything is fine.
            StatusBadge(outcome.level, text: outcome.label, showsText: false)
                .accessibilityHidden(true)
        }
    }

    private var accessibilityStatus: Text {
        if runState.isRunning { return Text(StatusLevel.running.label) }
        if let outcome = runState.lastRecord?.outcome { return Text(outcome.label) }
        return Text(verbatim: "")
    }
}

#Preview {
    let state = RunState(collectionID: SampleCollections.enpass.id)
    List {
        SidebarCollectionRow(collection: SampleCollections.enpass, runState: state, isRenaming: false) { _ in }
        SidebarCollectionRow(
            collection: SampleCollections.dotfiles, runState: RunState(collectionID: SampleCollections.dotfiles.id),
            isRenaming: true
        ) { _ in }
        SidebarCollectionRow(
            collection: SampleCollections.enpass, runState: state, isRenaming: false, isDropTarget: true
        ) { _ in }
    }
    .frame(width: 240)
}
