import SwiftUI

/// Placeholder docking point; replaced by work package B5.
struct TargetTreeView: View {
    var body: some View {
        ContentUnavailableView {
            Label {
                Text("Inhalt des Images", bundle: .module)
            } icon: {
                Image(systemName: "shippingbox")
            }
        } description: {
            Text("Folgt in einem späteren Arbeitsschritt.", bundle: .module)
        }
    }
}

#Preview {
    TargetTreeView()
}
