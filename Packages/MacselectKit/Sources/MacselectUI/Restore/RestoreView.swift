import SwiftUI

/// Placeholder docking point; replaced by work package B7.
struct RestoreView: View {
    var body: some View {
        ContentUnavailableView {
            Label {
                Text("Wiederherstellen", bundle: .module)
            } icon: {
                Image(systemName: "arrow.uturn.backward.circle")
            }
        } description: {
            Text("Folgt in einem späteren Arbeitsschritt.", bundle: .module)
        }
    }
}

#Preview {
    RestoreView()
}
