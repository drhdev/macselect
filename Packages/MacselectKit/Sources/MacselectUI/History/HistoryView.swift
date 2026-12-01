import SwiftUI

/// Placeholder docking point; replaced by work package B6.
struct HistoryView: View {
    var body: some View {
        ContentUnavailableView {
            Label {
                Text("History", bundle: .module)
            } icon: {
                Image(systemName: "clock.arrow.circlepath")
            }
        } description: {
            Text("Coming in a later step.", bundle: .module)
        }
    }
}

#Preview {
    HistoryView()
}
