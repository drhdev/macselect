import SwiftUI

/// Placeholder docking point; replaced by work package B4.
struct SourceBrowserView: View {
    var body: some View {
        ContentUnavailableView {
            Label {
                Text("Source", bundle: .module)
            } icon: {
                Image(systemName: "folder")
            }
        } description: {
            Text("Coming in a later step.", bundle: .module)
        }
    }
}

#Preview {
    SourceBrowserView()
}
