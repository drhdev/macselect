import SwiftUI

/// Placeholder content of the menu bar extra; replaced by work package B7.
struct MenuBarContent: View {
    @Environment(AppModel.self) private var appModel

    var body: some View {
        ForEach(appModel.collections) { collection in
            Text(collection.name)
        }
        Divider()
        SettingsLink {
            Text("Einstellungen …", bundle: .module)
        }
        .keyboardShortcut(",")
    }
}

/// Template symbol of the menu bar extra; status variants follow in B7.
struct MenuBarLabel: View {
    var body: some View {
        Image(systemName: "archivebox")
            .accessibilityLabel(Text(verbatim: "macselect"))
    }
}
