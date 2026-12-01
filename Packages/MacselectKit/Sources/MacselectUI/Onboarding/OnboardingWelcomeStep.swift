import SwiftUI

/// Step 1: one sentence on what the app does.
struct OnboardingWelcomeStep: View {
    var body: some View {
        VStack(spacing: Spacing.large) {
            Spacer()
            Image(systemName: "archivebox.fill")
                .font(.system(size: 56))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text("Welcome to macselect", bundle: .module)
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
            Text(
                "macselect backs up your most important files into an encrypted disk image – on a drive, a folder or your NAS.",
                bundle: .module
            )
            .font(.title3)
            .multilineTextAlignment(.center)
            .foregroundStyle(.secondary)
            .frame(maxWidth: 440)
            Text("Three steps: What? Where? Password.", bundle: .module)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(Spacing.extraLarge)
        .frame(maxWidth: .infinity)
    }
}

#Preview {
    OnboardingWelcomeStep()
        .frame(width: 600, height: 420)
        .environment(\.services, .preview)
}
