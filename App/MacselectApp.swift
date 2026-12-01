import MacselectUI
import SwiftUI

/// Entry point of the app. It only builds the services and hands them to the shared scenes.
@main
struct MacselectApp: App {
    @State private var appModel = AppModel(services: CompositionRoot.makeServices())

    var body: some Scene {
        MacselectScenes(appModel: appModel)
    }
}
