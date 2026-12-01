import MacselectModel
import MacselectPorts
import MacselectTestSupport
import SwiftUI

/// The file name template with a placeholder menu and a live example rendered through `FileNameRendering`
/// (concept §4.5). The template is stored on Return or when focus leaves, and only while it is valid.
struct FileNameTemplateField: View {
    let template: String
    let collectionName: String
    let onCommit: (String) -> Void

    @Environment(\.services) private var services
    @State private var draft = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            TextField(text: $draft) {
                Text("File name", bundle: .module)
            }
            .editsText()
            .font(.body.monospaced())
            .focused($isFocused)
            .onSubmit(commit)
            .onExitCommand {
                draft = template
                isFocused = false
            }
            .onChange(of: isFocused) { _, focused in
                if !focused { commit() }
            }
            .onChange(of: template, initial: true) { _, stored in
                if !isFocused { draft = stored }
            }
            .onDisappear(perform: commit)

            HStack(spacing: Spacing.small) {
                Menu {
                    ForEach(CollectionOptions.placeholders) { placeholder in
                        Button {
                            draft = CollectionOptions.inserting(placeholder.token, into: draft)
                            commit()
                        } label: {
                            Text(placeholder.title)
                        }
                    }
                } label: {
                    Text("Insert Placeholder", bundle: .module)
                }
                .fixedSize()
                Button {
                    draft = Action.defaultFileNameTemplate
                    commit()
                } label: {
                    Text("Use Default", bundle: .module)
                }
                .disabled(draft == Action.defaultFileNameTemplate)
            }

            exampleView
        }
    }

    // MARK: Example

    @ViewBuilder private var exampleView: some View {
        switch example {
        case .valid(let name):
            Label {
                Text("Example: \(name)", bundle: .module)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            } icon: {
                Image(systemName: "doc")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        case .invalid(let problem):
            Label {
                Text(problem.message)
            } icon: {
                Image(systemName: StatusLevel.error.symbolName)
            }
            .font(.caption)
            .foregroundStyle(StatusLevel.error.tint)
        }
    }

    private var example: CollectionOptions.FileNameExample {
        CollectionOptions.example(
            for: draft, collectionName: collectionName, renderer: services.fileNames, date: services.clock.now,
            timeZone: services.clock.calendar.timeZone,
            hostName: String(localized: LocalizedStringResource("My Mac", bundle: .macselectUI)))
    }

    // MARK: Commit

    private func commit() {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed != template else { return }
        guard !trimmed.isEmpty, services.fileNames.validate(trimmed) == nil else { return }
        onCommit(trimmed)
    }
}

#Preview {
    Form {
        Section {
            FileNameTemplateField(template: Action.defaultFileNameTemplate, collectionName: "Passwords & Keys") { _ in }
        }
    }
    .formStyle(.grouped)
    .frame(width: 440)
}
