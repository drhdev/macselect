import MacselectModel
import MacselectTestSupport
import SwiftUI

/// Content of the menu bar extra (concept §6.4): status per collection, one click starts it,
/// "Back Up All Now", open the app, restore, settings and quit.
struct MenuBarContent: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let launcher = CollectionRunLauncher(appModel: appModel)
        Group {
            if appModel.collections.isEmpty {
                Text("No collections yet", bundle: .module)
            }
            ForEach(appModel.collections) { collection in
                MenuBarCollectionItem(
                    collection: collection, runState: appModel.runState(for: collection.id),
                    start: { start(collection, with: launcher) })
            }
            Divider()
            Button {
                launcher.startAll()
            } label: {
                Text("Back Up All Now", bundle: .module)
            }
            .disabled(!appModel.collections.contains(where: launcher.canStartUnattended))
            Button {
                open(WindowID.main)
            } label: {
                Text("Open macselect…", bundle: .module)
            }
            Button {
                open(WindowID.restore)
            } label: {
                Text("Restore from Backup…", bundle: .module)
            }
            Divider()
            SettingsLink {
                Text("Settings…", bundle: .module)
            }
            .keyboardShortcut(",")
            Divider()
            Button {
                AppActivation.quit()
            } label: {
                Text("Quit macselect", bundle: .module)
            }
            .keyboardShortcut("q")
        }
        .task {
            if !appModel.isLoaded { await appModel.load() }
            await launcher.refreshLastRecords()
        }
    }

    /// Starts directly when possible; collections that ask for a password or have no destination
    /// open in the main window instead.
    private func start(_ collection: BackupCollection, with launcher: CollectionRunLauncher) {
        if launcher.canStartUnattended(collection) {
            launcher.start(collection, trigger: .menuBar)
        } else {
            appModel.selectedCollectionID = collection.id
            open(WindowID.main)
        }
    }

    private func open(_ id: String) {
        openWindow(id: id)
        AppActivation.activate()
    }
}

/// One collection row in the menu: symbol, name and status in words, never by color alone.
private struct MenuBarCollectionItem: View {
    let collection: BackupCollection
    let runState: RunState
    let start: () -> Void

    var body: some View {
        let status = MenuBarStatus(runState: runState)
        Button(action: start) {
            Label {
                Text(verbatim: "\(collection.name) – \(status.text)")
            } icon: {
                Image(systemName: status.level == .info ? collection.symbol : status.level.symbolName)
            }
        }
        .disabled(runState.isRunning)
        .accessibilityLabel(Text(verbatim: collection.name))
        .accessibilityValue(Text(verbatim: status.text))
        .accessibilityHint(Text("Starts a backup of this collection.", bundle: .module))
    }
}

#Preview {
    VStack(alignment: .leading) {
        MenuBarContent()
    }
    .padding()
    .environment(AppModel.preview)
    .environment(\.services, .preview)
}
