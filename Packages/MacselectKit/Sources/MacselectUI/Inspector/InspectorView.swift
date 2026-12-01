import SwiftUI

/// Placeholder docking point; replaced by work package B5.
struct InspectorView: View {
    var body: some View {
        ContentUnavailableView {
            Label {
                Text("Inspektor", bundle: .module)
            } icon: {
                Image(systemName: "info.circle")
            }
        } description: {
            Text("Folgt in einem späteren Arbeitsschritt.", bundle: .module)
        }
    }
}

#Preview {
    InspectorView()
}
