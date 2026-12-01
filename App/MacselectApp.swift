import MacselectUI
import SwiftUI

/// Entry point of the app. The app delegate owns the real services (composition root) and the lifecycle;
/// this type only hands the `AppModel` to the shared scenes, which inject the real `ServiceContainer` (E12).
@main
struct MacselectApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate

    var body: some Scene {
        MacselectScenes(appModel: appDelegate.appModel)
    }
}
