import SwiftUI

/// Placeholder docking point; replaced by work package B7.
struct SettingsView: View {
    var body: some View {
        ContentUnavailableView {
            Label {
                Text("Settings", bundle: .module)
            } icon: {
                Image(systemName: "gearshape")
            }
        } description: {
            Text("Coming in a later step.", bundle: .module)
        }
    }
}

#Preview {
    SettingsView()
}
