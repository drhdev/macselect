import SwiftUI

/// Placeholder docking point; replaced by work package B5.
struct InspectorView: View {
    var body: some View {
        ContentUnavailableView {
            Label {
                Text("Inspector", bundle: .module)
            } icon: {
                Image(systemName: "info.circle")
            }
        } description: {
            Text("Coming in a later step.", bundle: .module)
        }
    }
}

#Preview {
    InspectorView()
}
