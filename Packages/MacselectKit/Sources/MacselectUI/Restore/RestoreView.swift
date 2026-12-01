import SwiftUI

/// Placeholder docking point; replaced by work package B7.
struct RestoreView: View {
    var body: some View {
        ContentUnavailableView {
            Label {
                Text("Restore", bundle: .module)
            } icon: {
                Image(systemName: "arrow.uturn.backward.circle")
            }
        } description: {
            Text("Coming in a later step.", bundle: .module)
        }
    }
}

#Preview {
    RestoreView()
}
