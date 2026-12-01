import AppKit
import MacselectModel
import MacselectUI

/// Opens `.macselect` files from the Finder: a double click, "Open With" or a drop on the Dock icon
/// (concept: import/export). Each file is imported into the library through the collection store, which
/// gives it a new ID when the collection already exists and never changes the file itself. The last
/// imported collection is selected and the main window comes forward.
///
/// Files that arrive while the app is still launching wait until the collections are loaded, so the
/// launch load cannot overwrite the imported collections in the list.
final class CollectionDocumentOpener {
    /// The file name extension of exported collections (`local.macselect.collection` in `App-Info.plist`).
    static let fileExtension = "macselect"

    private let appModel: AppModel
    private var pendingURLs: [URL] = []
    private var isReady = false
    private var importTask: Task<Void, Never>?

    init(appModel: AppModel) {
        self.appModel = appModel
    }

    /// Accepts the files the system asks the app to open; other file types are ignored.
    func open(_ urls: [URL]) {
        let documents = urls.filter { $0.isFileURL && $0.pathExtension.lowercased() == Self.fileExtension }
        if documents.count < urls.count {
            AppLog.lifecycle.info(
                "Ignored \(urls.count - documents.count, privacy: .public) files that are no collections")
        }
        guard !documents.isEmpty else { return }
        pendingURLs.append(contentsOf: documents)
        if isReady { importPending() }
    }

    /// Called once the launch has loaded the collections; imports the files that arrived before.
    func launchDidLoadCollections() {
        isReady = true
        importPending()
    }

    /// Stops a running import when the app quits.
    func cancel() {
        importTask?.cancel()
        pendingURLs.removeAll()
    }

    // MARK: Import

    private func importPending() {
        guard importTask == nil, !pendingURLs.isEmpty else { return }
        let urls = pendingURLs
        pendingURLs.removeAll()
        importTask = Task(priority: .userInitiated) {
            await importDocuments(urls)
            importTask = nil
            // Files that arrived during this import.
            importPending()
        }
    }

    private func importDocuments(_ urls: [URL]) async {
        let store = appModel.services.collections
        var imported: [BackupCollection] = []
        var firstError: MacselectError?
        for url in urls {
            if Task.isCancelled { return }
            do {
                imported.append(try await store.importCollection(from: url))
            } catch {
                AppLog.lifecycle.error(
                    "Import of \(url.path(percentEncoded: false), privacy: .private) failed: \(String(describing: error), privacy: .private)"
                )
                if firstError == nil { firstError = error }
            }
        }
        if !imported.isEmpty { add(imported) }
        showMainWindow()
        // Shown by the main window once it is up.
        if let firstError { appModel.presentedError = firstError }
        AppLog.lifecycle.info(
            "Opened \(imported.count, privacy: .public) of \(urls.count, privacy: .public) collection files")
    }

    /// Adds the imported collections to the list and selects the last one. The import is undoable on the main
    /// window's undo manager, the same stack the editor uses; `AppModel` also tells the triggers.
    private func add(_ imported: [BackupCollection]) {
        appModel.addImportedCollections(imported, undoManager: appModel.openEditor?.undoManager)
    }

    /// Brings an open main window forward (also a minimized one), or opens one. The main window shows the
    /// selection and the error.
    private func showMainWindow() {
        NSApplication.shared.activate()
        let existing = NSApplication.shared.windows.first { window in
            (window.isVisible || window.isMiniaturized) && Self.isMainWindow(window)
        }
        if let window = existing {
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
        } else {
            appModel.openMainWindow?()
        }
    }

    /// SwiftUI names the windows of a `WindowGroup` after its scene ID (`main-AppWindow-1`). Restore,
    /// History and Settings are other scenes, so they never count as the main window.
    private static func isMainWindow(_ window: NSWindow) -> Bool {
        guard window.canBecomeMain, let identifier = window.identifier?.rawValue else { return false }
        return identifier == WindowID.main || identifier.hasPrefix("\(WindowID.main)-")
    }
}
