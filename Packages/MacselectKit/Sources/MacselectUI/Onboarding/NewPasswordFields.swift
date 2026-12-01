import MacselectPorts
import SwiftUI

/// Password entered twice, strength meter, generator button and the generated password shown once.
/// Used by the setup assistant and the settings; the owning model checks and stores the password.
struct NewPasswordFields: View {
    @Binding var password: String
    @Binding var confirmation: String
    let strength: PasswordStrength?
    let validation: PasswordValidation
    /// The password the generator just produced, shown so the user can save it.
    let generatedPassword: String?
    let generate: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            SecureField(text: $password) {
                Text("Password", bundle: .module)
            }
            .textContentType(.newPassword)
            SecureField(text: $confirmation) {
                Text("Repeat Password", bundle: .module)
            }
            .textContentType(.newPassword)
            PasswordStrengthMeter(strength: strength)
            if let hint = validation.hint {
                Label {
                    Text(hint)
                } icon: {
                    Image(systemName: StatusLevel.warning.symbolName)
                        .foregroundStyle(StatusLevel.warning.tint)
                }
                .font(.callout)
            }
            Button(action: generate) {
                Label {
                    Text("Generate Strong Password", bundle: .module)
                } icon: {
                    Image(systemName: "wand.and.stars")
                }
            }
            if let generatedPassword {
                GroupBox {
                    VStack(alignment: .leading, spacing: Spacing.extraSmall) {
                        Text(verbatim: generatedPassword)
                            .font(.body.monospaced())
                            .textSelection(.enabled)
                            .accessibilityLabel(Text("Generated password", bundle: .module))
                            .accessibilityValue(Text(verbatim: generatedPassword))
                        Text(
                            "Save this password in your password manager now. Without it, your backups cannot be opened.",
                            bundle: .module
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}

#Preview {
    @Previewable @State var password = "korrekt-pferd"
    @Previewable @State var confirmation = "korrekt"
    NewPasswordFields(
        password: $password, confirmation: $confirmation, strength: .good, validation: .mismatch,
        generatedPassword: "korrekt-pferd-batterie-heftklammer", generate: {}
    )
    .padding()
    .frame(width: 420)
    .environment(\.services, .preview)
}
