import AppKit
import MacselectModel
import UniformTypeIdentifiers

/// Open and save panels for importing and exporting `.macselect` files ("Save As…", concept §4.1).
/// AppKit, because SwiftUI's file exporter writes the file itself, while the collection store must write it
/// (without bookmark data). The panels only return a URL; reading and writing go through `CollectionStoring`.
enum CollectionFilePanels {
    /// The document type declared by the app (`Config/App-Info.plist`).
    static let collectionType = UTType(exportedAs: "local.macselect.collection", conformingTo: .json)

    /// Asks for a `.macselect` file and imports it.
    static func importCollection(appModel: AppModel, undoManager: UndoManager?) async {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [collectionType, .json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = String(
            localized: LocalizedStringResource("Choose a collection to import.", bundle: .macselectUI))
        guard panel.runModal() == .OK, let url = panel.url else { return }
        await appModel.importCollection(from: url, undoManager: undoManager)
    }

    /// Asks where to save a copy of a collection and exports it there.
    static func export(_ id: CollectionID, appModel: AppModel, editor: EditorModel?) async {
        guard let collection = appModel.collections.first(where: { $0.id == id }) else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [collectionType]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = collection.name
        guard panel.runModal() == .OK, let url = panel.url else { return }
        await appModel.exportCollection(id, to: url, editor: editor)
    }
}
