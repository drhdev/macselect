import SwiftUI

/// Placeholder docking point; replaced by work package B5.
struct TargetTreeView: View {
    var body: some View {
        ContentUnavailableView {
            Label {
                Text("Image Contents", bundle: .module)
            } icon: {
                Image(systemName: "shippingbox")
            }
        } description: {
            Text("Coming in a later step.", bundle: .module)
        }
    }
}

#Preview {
    TargetTreeView()
}
