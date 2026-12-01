import SwiftUI

/// Placeholder docking point; replaced by work package B7.
struct OnboardingView: View {
    var body: some View {
        ContentUnavailableView {
            Label {
                Text("Einrichtung", bundle: .module)
            } icon: {
                Image(systemName: "sparkles")
            }
        } description: {
            Text("Folgt in einem späteren Arbeitsschritt.", bundle: .module)
        }
    }
}

#Preview {
    OnboardingView()
}
