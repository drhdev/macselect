import MacselectModel
import MacselectPorts
import MacselectTestSupport
import SwiftUI

/// Asks for the password of a collection that is set to "ask on every run" and starts the run with it.
/// The entered text is cleared as soon as the sheet closes; it is handed on only as `SecretData`.
struct RunPasswordPrompt: View {
    let collection: BackupCollection

    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    @FocusState private var isFieldFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            Text("Password for “\(collection.name)”", bundle: .module)
                .font(.headline)
            Text("This collection asks for its password on every backup.", bundle: .module)
                .foregroundStyle(.secondary)
            SecureField(text: $password) {
                Text("Password", bundle: .module)
            }
            .focused($isFieldFocused)
            .onSubmit(start)
            HStack {
                Spacer()
                Button(role: .cancel) {
                    close()
                } label: {
                    Text("Cancel", bundle: .module)
                }
                .keyboardShortcut(.cancelAction)
                Button(action: start) {
                    Text("Back Up", bundle: .module)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(password.isEmpty)
            }
        }
        .padding(Spacing.extraLarge)
        .frame(width: 360)
        .onAppear { isFieldFocused = true }
        .onDisappear { password = "" }
    }

    private func start() {
        guard !password.isEmpty else { return }
        appModel.startRun(for: collection, password: SecretData(password))
        close()
    }

    private func close() {
        password = ""
        dismiss()
    }
}

#Preview {
    RunPasswordPrompt(collection: SampleCollections.enpass)
        .environment(AppModel.preview)
}
