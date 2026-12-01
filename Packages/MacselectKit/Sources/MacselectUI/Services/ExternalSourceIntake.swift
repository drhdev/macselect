import Foundation
import MacselectModel
import MacselectPorts

/// Takes files and folders handed to macselect from outside the window (Services menu, drop onto the menu
/// bar icon), asks which collection they go to and adds them. The menus are injected, so the flow is
/// testable without AppKit.
public final class ExternalSourceIntake {
    /// What happened to a batch of files.
    public enum Outcome: Equatable, Sendable {
        case added(collectionID: CollectionID, CollectionSourceAdder.Result)
        /// There is no collection to add to.
        case noCollections
        /// The user dismissed the chooser.
        case dismissed
        /// Nothing usable arrived (no file URLs), or the collection vanished.
        case nothingAdded
    }

    /// Shows the chooser and returns the picked collection, or `nil` when dismissed.
    public typealias Chooser = ([CollectionChoice.Option]) async -> CollectionID?

    let appModel: AppModel
    private let adder: CollectionSourceAdder
    private let chooser: Chooser
    private let editor: () -> EditorModel?
    private let undoManager: () -> UndoManager?

    /// - Parameters:
    ///   - appModel: holds the collections and saves the change.
    ///   - chooser: shows the collection menu, e.g. `CollectionChooserMenu.choose(from:)`.
    ///   - editor: the window's editor, so an open working copy gets the new items too.
    ///   - undoManager: the window's undo manager, if the window is open.
    public init(
        appModel: AppModel, chooser: @escaping Chooser, editor: @escaping () -> EditorModel? = { nil },
        undoManager: @escaping () -> UndoManager? = { nil }
    ) {
        self.appModel = appModel
        self.adder = CollectionSourceAdder(appModel: appModel)
        self.chooser = chooser
        self.editor = editor
        self.undoManager = undoManager
    }

    /// Whether a drop can be accepted at all; used to refuse drags while there is no collection.
    public var acceptsFiles: Bool { !appModel.collections.isEmpty }

    /// Asks for the collection if needed and adds `urls` to it.
    @discardableResult
    public func receive(_ urls: [URL]) async -> Outcome {
        let files = urls.filter(\.isFileURL)
        guard !files.isEmpty else { return .nothingAdded }
        if !appModel.isLoaded { await appModel.load() }
        let collectionID: CollectionID
        switch CollectionChoice.make(collections: appModel.collections, selectedID: appModel.selectedCollectionID) {
        case .noCollections:
            return .noCollections
        case .only(let id):
            collectionID = id
        case .ask(let options):
            guard let picked = await chooser(options) else { return .dismissed }
            collectionID = picked
        }
        guard
            let result = await adder.add(
                files, to: collectionID, editor: editor(), undoManager: undoManager())
        else { return .nothingAdded }
        return .added(collectionID: collectionID, result)
    }
}
