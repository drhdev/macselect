import SwiftUI

/// All scenes of the app. The app target's `@main` type only creates the `AppModel` with the real services
/// and returns this scene.
public struct MacselectScenes: Scene {
    private let appModel: AppModel

    public init(appModel: AppModel) {
        self.appModel = appModel
    }

    public var body: some Scene {
        WindowGroup(id: WindowID.main) {
            MainWindow(home: appModel.services.paths.userHome)
                .environment(appModel)
                .environment(\.services, appModel.services)
        }
        .commands { MacselectCommands() }
        // Files opened from the Finder are imported by the app delegate, which brings this window forward
        // itself; SwiftUI must not open another window for the open-document event.
        .handlesExternalEvents(matching: [])

        Window(Text("Restore", bundle: .module), id: WindowID.restore) {
            RestoreView()
                .environment(appModel)
                .environment(\.services, appModel.services)
        }

        Window(Text("History", bundle: .module), id: WindowID.history) {
            HistoryView()
                .environment(appModel)
                .environment(\.services, appModel.services)
        }

        Settings {
            SettingsView()
                .environment(appModel)
                .environment(\.services, appModel.services)
        }

        MenuBarExtra {
            MenuBarContent()
                .environment(appModel)
                .environment(\.services, appModel.services)
        } label: {
            MenuBarLabel()
                .environment(appModel)
        }
        .menuBarExtraStyle(.menu)
    }
}
