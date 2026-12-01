import SwiftUI

/// Placeholder docking point; replaced by work package B7.
struct SettingsView: View {
    var body: some View {
        ContentUnavailableView {
            Label {
                Text("Einstellungen", bundle: .module)
            } icon: {
                Image(systemName: "gearshape")
            }
        } description: {
            Text("Folgt in einem späteren Arbeitsschritt.", bundle: .module)
        }
    }
}

#Preview {
    SettingsView()
}
