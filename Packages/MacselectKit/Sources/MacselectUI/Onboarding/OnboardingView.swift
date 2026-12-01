import SwiftUI

/// Placeholder docking point; replaced by work package B7.
struct OnboardingView: View {
    var body: some View {
        ContentUnavailableView {
            Label {
                Text("Setup", bundle: .module)
            } icon: {
                Image(systemName: "sparkles")
            }
        } description: {
            Text("Coming in a later step.", bundle: .module)
        }
    }
}

#Preview {
    OnboardingView()
}
