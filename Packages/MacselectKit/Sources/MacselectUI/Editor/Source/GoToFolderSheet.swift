import MacselectModel
import SwiftUI

/// "Go to Folder" (`⌘⇧G`) with autocompletion, for paths like `~/Library/Application Support/…`.
/// Tab takes the first suggestion, Return opens the path, Escape cancels.
struct GoToFolderSheet: View {
    @Environment(EditorModel.self) private var editor
    @Environment(\.services) private var services
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var completions: [URL] = []
    @State private var error: MacselectError?
    @FocusState private var isFieldFocused: Bool

    /// Pause before suggestions are looked up, so typing stays fluid (CLAUDE.md 3a).
    private static let debounce: Duration = .milliseconds(150)

    var body: some View {
        let home = services.paths.userHome
        VStack(alignment: .leading, spacing: Spacing.medium) {
            Text("Go to Folder", bundle: .module)
                .font(.headline)
            TextField(text: $text, prompt: Text(verbatim: "~/Library/Application Support/")) {
                Text("Path", bundle: .module)
            }
            .editsText()
            .textFieldStyle(.roundedBorder)
            .focused($isFieldFocused)
            .onSubmit(go)
            .onKeyPress(.tab) {
                guard let first = completions.first else { return .ignored }
                text = SourcePathCompletion.text(for: first, home: home)
                return .handled
            }
            .accessibilityHint(Text("Type a path. Tab completes the first suggestion.", bundle: .module))

            if !completions.isEmpty {
                List(completions, id: \.self) { url in
                    Button {
                        text = SourcePathCompletion.text(for: url, home: home)
                        isFieldFocused = true
                    } label: {
                        Label {
                            Text(SourcePath.display(url, home: home))
                        } icon: {
                            Image(systemName: "folder")
                        }
                    }
                    .buttonStyle(.plain)
                }
                .frame(height: 160)
                .accessibilityLabel(Text("Suggestions", bundle: .module))
            }

            if let error {
                Label {
                    Text(error.message)
                } icon: {
                    Image(systemName: StatusLevel.warning.symbolName)
                        .foregroundStyle(StatusLevel.warning.tint)
                }
                .font(.callout)
            }

            HStack {
                Spacer()
                Button(role: .cancel) {
                    dismiss()
                } label: {
                    Text("Cancel", bundle: .module)
                }
                .keyboardShortcut(.cancelAction)
                Button(action: go) {
                    Text("Go", bundle: .module)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(Spacing.large)
        .frame(width: 420)
        .onAppear { isFieldFocused = true }
        .task(id: text) {
            error = nil
            try? await Task.sleep(for: Self.debounce)
            guard !Task.isCancelled else { return }
            let found = await editor.folderCompletions(for: text, home: home, using: services.fileSystem)
            if !Task.isCancelled { completions = found }
        }
    }

    private func go() {
        let typed = text
        Task {
            do throws(MacselectError) {
                try await editor.goToFolder(typed, home: services.paths.userHome, using: services.fileSystem)
                dismiss()
            } catch {
                self.error = error
            }
        }
    }
}

#Preview(traits: .sourceBrowser) {
    GoToFolderSheet()
}
