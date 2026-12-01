import SwiftUI

/// Step 4: the default password, entered twice, with strength meter and generator.
struct OnboardingPasswordStep: View {
    @Bindable var model: OnboardingModel

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.large) {
            OnboardingStepHeader(
                title: LocalizedStringResource("Choose a password", bundle: .macselectUI),
                subtitle: LocalizedStringResource(
                    "It encrypts every backup. macselect keeps it in your keychain.", bundle: .macselectUI))
            NewPasswordFields(
                password: $model.password, confirmation: $model.confirmation, strength: model.strength,
                validation: model.passwordValidation, generatedPassword: model.generatedPassword,
                generate: model.generatePassword
            )
            .frame(maxWidth: 420, alignment: .leading)
            Label {
                Text(
                    "Also store this password in your password manager. You need it to open a backup on another Mac.",
                    bundle: .module)
            } icon: {
                Image(systemName: StatusLevel.info.symbolName)
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            if model.isWorking {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel(Text("Creating your first collection", bundle: .module))
            }
        }
        .padding(Spacing.extraLarge)
    }
}

#Preview {
    OnboardingPasswordStep(model: OnboardingModel(appModel: .preview))
        .frame(width: 620, height: 460)
        .environment(\.services, .preview)
}
