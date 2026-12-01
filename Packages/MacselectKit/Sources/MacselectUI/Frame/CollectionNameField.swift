import MacselectModel
import MacselectTestSupport
import SwiftUI

/// The collection name, renamed by clicking it (concept §6.1 point 2). Commits on Return or when focus
/// leaves; Escape and blank names restore the old name.
struct CollectionNameField: View {
    let collection: BackupCollection
    var font: Font = .title3.weight(.semibold)
    let onRename: (String) -> Void

    @State private var draft = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        TextField(text: $draft) {
            Text("Collection name", bundle: .module)
        }
        .editsText()
        .textFieldStyle(.plain)
        .font(font)
        .focused($isFocused)
        .fixedSize()
        .onSubmit(commit)
        .onExitCommand {
            draft = collection.name
            isFocused = false
        }
        .onChange(of: isFocused) { _, focused in
            if !focused { commit() }
        }
        .onChange(of: collection.name, initial: true) { _, name in
            if !isFocused { draft = name }
        }
        .help(Text("Click to rename", bundle: .module))
    }

    private func commit() {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == collection.name {
            draft = collection.name
        } else {
            onRename(trimmed)
        }
    }
}

#Preview {
    CollectionNameField(collection: SampleCollections.enpass) { _ in }
        .padding()
}
