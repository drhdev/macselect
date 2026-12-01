import SwiftUI

/// The folder on a removable drive that receives the images. Stored on Return or when focus leaves;
/// an empty field means the top level of the drive. Paths that would leave the drive are refused.
struct DriveSubfolderField: View {
    let subfolder: String
    let onCommit: (String) -> Void

    @State private var draft = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.extraSmall) {
            TextField(text: $draft, prompt: Text("Top level of the drive", bundle: .module)) {
                Text("Folder on the drive", bundle: .module)
            }
            .editsText()
            .focused($isFocused)
            .onSubmit(commit)
            .onExitCommand {
                draft = subfolder
                isFocused = false
            }
            .onChange(of: isFocused) { _, focused in
                if !focused { commit() }
            }
            .onChange(of: subfolder, initial: true) { _, stored in
                if !isFocused { draft = stored }
            }
            if CollectionOptions.normalizedSubfolder(draft) == nil {
                Label {
                    Text("Use folder names without “.” or “..”.", bundle: .module)
                } icon: {
                    Image(systemName: StatusLevel.error.symbolName)
                }
                .font(.caption)
                .foregroundStyle(StatusLevel.error.tint)
            }
        }
    }

    private func commit() {
        guard let normalized = CollectionOptions.normalizedSubfolder(draft) else { return }
        if normalized != subfolder {
            onCommit(normalized)
        }
        if !isFocused { draft = normalized }
    }
}

#Preview {
    Form {
        DriveSubfolderField(subfolder: "macselect") { _ in }
        DriveSubfolderField(subfolder: "") { _ in }
    }
    .formStyle(.grouped)
    .frame(width: 380)
}
