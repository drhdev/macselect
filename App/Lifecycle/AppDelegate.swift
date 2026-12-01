import AppIntents
import AppKit
import MacselectUI
import UserNotifications

/// Launch, window and termination behavior of the app (CLAUDE.md 3b "Lifecycle").
///
/// - Launch: removes orphaned temporary images (E24), loads the collections and starts the trigger coordinator.
///   Runs requested earlier wait for the cleanup.
/// - Opening `.macselect` files from the Finder imports them once the collections are loaded.
/// - Closing the last window keeps the app in the menu bar; the Dock icon follows the open windows.
/// - Quit: stops the triggers, cancels running runs and waits for their cleanup before the app ends.
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// How long quitting waits for cancelled runs to clean up (detach images, delete partial files).
    static let shutdownTimeout: Duration = .seconds(30)

    let composition: AppComposition
    let appModel: AppModel
    private let activationPolicy = ActivationPolicyController()
    private let notificationResponder: NotificationResponder
    /// "Add to macselect" in the Services menu.
    private let servicesProvider: MacselectServicesProvider
    /// Dropping files on the menu bar icon.
    private let menuBarDrop: MenuBarDropTarget
    /// `.macselect` files opened from the Finder or dropped on the Dock icon.
    private let documentOpener: CollectionDocumentOpener
    private var launchTask: Task<Void, Never>?
    private var isTerminating = false

    override init() {
        composition = CompositionRoot.makeComposition()
        appModel = AppModel(services: composition.services)
        composition.defaultMaxAge.appModel = appModel
        notificationResponder = NotificationResponder(appModel: appModel)
        servicesProvider = MacselectServicesProvider(appModel: appModel)
        menuBarDrop = MenuBarDropTarget(appModel: appModel)
        documentOpener = CollectionDocumentOpener(appModel: appModel)
        super.init()
        // `@Dependency` in the Shortcuts action and its entity query.
        let appModel = appModel
        AppDependencyManager.shared.add(dependency: appModel)
    }

    // MARK: Launch

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Set before launch completes, so a click on a notification that launched the app is delivered.
        UNUserNotificationCenter.current().delegate = notificationResponder
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        activationPolicy.start()
        NSApp.servicesProvider = servicesProvider
        menuBarDrop.install()
        MacselectShortcuts.updateAppShortcutParameters()
        let composition = composition
        let appModel = appModel
        let documentOpener = documentOpener
        let mirror = AutomaticRunMirror(appModel: appModel)
        composition.runner.observeAutomaticRuns { snapshot in
            await mirror.show(snapshot)
        }
        launchTask = Task(priority: .utility) {
            // A run of the command-line tool keeps its temporary image in the same folder; it is not an orphan.
            if composition.runLock.isAnyHeld() {
                AppLog.lifecycle.info("Another macselect process is backing up; orphan cleanup skipped")
            } else {
                await composition.executor.removeOrphanedTemporaryImages()
            }
            composition.runner.markReady()
            if !appModel.isLoaded { await appModel.load() }
            guard !Task.isCancelled else { return }
            await composition.triggers.start(with: appModel.collections)
            documentOpener.launchDidLoadCollections()
            AppLog.lifecycle.info("Launch finished with \(appModel.collections.count, privacy: .public) collections")
        }
    }

    // MARK: Documents

    func application(_ application: NSApplication, open urls: [URL]) {
        documentOpener.open(urls)
    }

    // MARK: Windows

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    // MARK: Termination

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !isTerminating else { return .terminateLater }
        isTerminating = true
        launchTask?.cancel()
        activationPolicy.stop()
        menuBarDrop.uninstall()
        documentOpener.cancel()
        let composition = composition
        Task(priority: .userInitiated) {
            await composition.triggers.stop()
            await composition.runner.cancelAllAndWait(timeout: Self.shutdownTimeout)
            AppLog.lifecycle.info("Ready to quit")
            NSApplication.shared.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}
