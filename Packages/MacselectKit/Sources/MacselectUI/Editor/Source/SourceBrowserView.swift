import SwiftUI

/// Placeholder docking point; replaced by work package B4.
struct SourceBrowserView: View {
    var body: some View {
        ContentUnavailableView {
            Label {
                Text("Quelle", bundle: .module)
            } icon: {
                Image(systemName: "folder")
            }
        } description: {
            Text("Folgt in einem späteren Arbeitsschritt.", bundle: .module)
        }
    }
}

#Preview {
    SourceBrowserView()
}
