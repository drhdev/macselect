import SwiftUI

/// Placeholder docking point; replaced by work package B6.
struct HistoryView: View {
    var body: some View {
        ContentUnavailableView {
            Label {
                Text("Verlauf", bundle: .module)
            } icon: {
                Image(systemName: "clock.arrow.circlepath")
            }
        } description: {
            Text("Folgt in einem späteren Arbeitsschritt.", bundle: .module)
        }
    }
}

#Preview {
    HistoryView()
}
