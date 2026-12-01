import MacselectModel
import MacselectPorts
import MacselectTestSupport
import SwiftUI

/// "Password" section of the "Where" popover: default or own password, and "ask on every backup".
struct PasswordChoiceSection: View {
    let collection: BackupCollection
    /// The main window's undo manager, passed in through the "Where" popover (not the popover window's own).
    let undoManager: UndoManager?

    @Environment(AppModel.self) private var appModel
    @Environment(EditorModel.self) private var editor
    @Environment(\.services) private var services
    @State private var hasOwnPassword = false
    @State private var isEnteringPassword = false
    @State private var password = ""
    @State private var confirmation = ""
    @State private var isShowingPassword = false

    private enum Choice: Hashable {
        case standard, own
    }

    var body: some View {
        Section {
            Picker(selection: choice) {
                Text("Default password", bundle: .module).tag(Choice.standard)
                Text("Own password", bundle: .module).tag(Choice.own)
            } label: {
                Text("Password", bundle: .module)
            }
            if case .collection(_, let version) = collection.action.password {
                Text("Own password, version \(version)", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if isEnteringPassword {
                entryFields
            }
            Toggle(isOn: askEachRun) {
                Text("Ask for the password on every backup", bundle: .module)
            }
        } header: {
            Text("Encryption", bundle: .module)
        } footer: {
            Text("Without the password the backup is lost. Store it in your password manager.", bundle: .module)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .task(id: collection.id) {
            hasOwnPassword = await appModel.hasOwnPassword(collection.id)
        }
        .onDisappear(perform: clearFields)
    }

    private var choice: Binding<Choice> {
        Binding(
            get: {
                if case .collection = collection.action.password { return .own }
                return isEnteringPassword ? .own : .standard
            },
            set: { newChoice in
                switch newChoice {
                case .standard:
                    clearFields()
                    appModel.choosePassword(.default, for: collection.id, undoManager: undoManager, editor: editor)
                case .own:
                    if hasOwnPassword {
                        let id = collection.id
                        Task {
                            await appModel.chooseOwnPassword(for: id, undoManager: undoManager, editor: editor)
                        }
                    } else {
                        isEnteringPassword = true
                    }
                }
            })
    }

    private var askEachRun: Binding<Bool> {
        Binding(
            get: { collection.action.askPasswordEachRun },
            set: { value in
                appModel.updateCollection(
                    collection.id, \.action.askPasswordEachRun, to: value,
                    actionName: LocalizedStringResource("Change Password Choice", bundle: .macselectUI),
                    undoManager: undoManager, editor: editor)
            })
    }

    // MARK: Entry

    private var problem: PasswordEntry.Problem? {
        PasswordEntry.problem(password: SecretData(password), confirmation: SecretData(confirmation))
    }

    @ViewBuilder private var entryFields: some View {
        Group {
            if isShowingPassword {
                TextField(text: $password) { Text("New password", bundle: .module) }
                    .editsText()
            } else {
                SecureField(text: $password) { Text("New password", bundle: .module) }
                    .editsText()
            }
            SecureField(text: $confirmation) { Text("Repeat password", bundle: .module) }
                .editsText()
        }
        .textContentType(.newPassword)
        HStack {
            if !password.isEmpty {
                let strength = services.passwordAssistant.strength(of: SecretData(password))
                Text("Strength: \(String(localized: PasswordEntry.label(for: strength)))", bundle: .module)
                    .font(.caption)
            }
            Spacer()
            Toggle(isOn: $isShowingPassword) { Text("Show", bundle: .module) }
                .toggleStyle(.checkbox)
            Button {
                let generated = PasswordEntry.text(of: services.passwordAssistant.generatePassword())
                password = generated
                confirmation = generated
                isShowingPassword = true
            } label: {
                Text("Generate Strong Password", bundle: .module)
            }
        }
        if let problem, !confirmation.isEmpty {
            Label {
                Text(PasswordEntry.message(for: problem))
            } icon: {
                Image(systemName: StatusLevel.warning.symbolName)
                    .foregroundStyle(StatusLevel.warning.tint)
            }
            .font(.caption)
        }
        HStack {
            Spacer()
            Button(role: .cancel, action: clearFields) { Text("Cancel", bundle: .module) }
            Button(action: save) { Text("Save Password", bundle: .module) }
                .disabled(problem != nil)
        }
    }

    private func save() {
        guard problem == nil else { return }
        let secret = SecretData(password)
        clearFields()
        Task {
            if await appModel.setOwnPassword(secret, for: collection.id, undoManager: undoManager, editor: editor) {
                hasOwnPassword = true
            }
        }
    }

    private func clearFields() {
        password = ""
        confirmation = ""
        isShowingPassword = false
        isEnteringPassword = false
    }
}

#Preview {
    Form {
        PasswordChoiceSection(collection: SampleCollections.enpass, undoManager: nil)
    }
    .formStyle(.grouped)
    .frame(width: 400)
    .environment(AppModel.preview)
    .environment(EditorModel(sourceLocation: ServiceContainer.preview.paths.userHome))
}
