import SwiftUI

/// The default password: status, change with strength meter and generator.
struct PasswordSettingsTab: View {
    @Bindable var model: SettingsModel

    var body: some View {
        Form {
            Section {
                if model.isDefaultPasswordStored {
                    StatusBadge(
                        .ok,
                        text: LocalizedStringResource(
                            "Default password is stored in your keychain (version \(model.settings.defaultPasswordVersion)).",
                            bundle: .macselectUI))
                } else {
                    StatusBadge(
                        .warning,
                        text: LocalizedStringResource(
                            "No default password yet. Collections using it cannot be backed up.",
                            bundle: .macselectUI))
                }
            } header: {
                Text("Default Password", bundle: .module)
            }
            if !model.ownPasswordCollections.isEmpty {
                Section {
                    ForEach(model.ownPasswordCollections) { item in
                        LabeledContent {
                            Text("Version \(item.version)", bundle: .module)
                        } label: {
                            Text(item.name)
                        }
                    }
                } header: {
                    Text("Collections With Their Own Password", bundle: .module)
                }
            }
            Section {
                NewPasswordFields(
                    password: $model.newPassword, confirmation: $model.confirmation, strength: model.strength,
                    validation: model.passwordValidation, generatedPassword: model.generatedPassword,
                    generate: model.generatePassword)
                Text(
                    "A new default password applies only to new backups. Existing disk images keep the password they were created with.",
                    bundle: .module
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                HStack {
                    if model.passwordSaved {
                        StatusBadge(.ok, text: LocalizedStringResource("Password saved", bundle: .macselectUI))
                    }
                    Spacer()
                    Button {
                        Task { await model.saveDefaultPassword() }
                    } label: {
                        if model.isDefaultPasswordStored {
                            Text("Change Default Password", bundle: .module)
                        } else {
                            Text("Save Default Password", bundle: .module)
                        }
                    }
                    .disabled(!model.passwordValidation.isAcceptable || model.isWorking)
                }
            } header: {
                if model.isDefaultPasswordStored {
                    Text("New Password", bundle: .module)
                } else {
                    Text("Set Password", bundle: .module)
                }
            }
        }
        .formStyle(.grouped)
    }
}

#Preview {
    PasswordSettingsTab(model: SettingsModel(appModel: .preview))
        .frame(width: 520, height: 460)
        .environment(\.services, .preview)
}
