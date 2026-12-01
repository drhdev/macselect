import MacselectModel
import MacselectPorts
import MacselectTestSupport
import SwiftUI

/// The sidebar: collections with symbol, color and status at the top, locations below (concept §6.2).
/// Also presents errors of the app model and publishes the window's models to the menu commands.
struct SidebarView: View {
    @Environment(AppModel.self) private var appModel
    @Environment(EditorModel.self) private var editor
    @Environment(\.services) private var services
    @Environment(\.undoManager) private var undoManager
    @State private var selection: SidebarItem?
    @State private var renamingID: CollectionID?
    /// Collection whose symbol and color popover is open.
    @State private var appearanceID: CollectionID?
    /// Collection row a file drag is hovering over.
    @State private var dropTargetID: CollectionID?
    @State private var mountedVolumes: [VolumeInfo] = []

    private enum SidebarItem: Hashable {
        case collection(CollectionID)
        case location(URL)
    }

    var body: some View {
        List(selection: $selection) {
            Section {
                ForEach(appModel.collections) { collection in
                    SidebarCollectionRow(
                        collection: collection, runState: appModel.runState(for: collection.id),
                        isRenaming: renamingID == collection.id, isDropTarget: dropTargetID == collection.id
                    ) { name in
                        finishRenaming(collection.id, name: name)
                    }
                    .tag(SidebarItem.collection(collection.id))
                    .contextMenu { contextMenu(for: collection) }
                    .popover(isPresented: isAppearancePresented(collection.id), arrowEdge: .trailing) {
                        CollectionAppearancePicker(collection: collection, undoManager: undoManager)
                    }
                    .dropDestination(for: URL.self) { urls, _ in
                        drop(urls, on: collection.id)
                    } isTargeted: { targeted in
                        if targeted {
                            dropTargetID = collection.id
                        } else if dropTargetID == collection.id {
                            dropTargetID = nil
                        }
                    }
                }
            } header: {
                Text("Collections", bundle: .module)
            }

            Section {
                ForEach(SidebarLocation.favorites(home: services.paths.userHome)) { location in
                    locationRow(location)
                }
                ForEach(SidebarLocation.volumes(mountedVolumes)) { location in
                    locationRow(location)
                }
            } header: {
                Text("Locations", bundle: .module)
            }
        }
        .listStyle(.sidebar)
        .onDeleteCommand {
            if case .collection(let id) = selection {
                appModel.deleteCollection(id, undoManager: undoManager, editor: editor)
            }
        }
        .safeAreaInset(edge: .bottom) { newCollectionButton }
        .onChange(of: selection) { _, item in
            switch item {
            case .collection(let id): appModel.selectedCollectionID = id
            case .location(let url): editor.showInSource(url)
            case nil: break
            }
        }
        .onChange(of: appModel.selectedCollectionID, initial: true) { _, id in
            if let id { selection = .collection(id) }
        }
        .task(id: appModel.collections.map(\.id)) {
            await appModel.refreshMissingLastRecords()
        }
        .task {
            await observeVolumes()
        }
        .alert(isPresented: isErrorPresented, error: appModel.presentedError.map(PresentedError.init)) { _ in
            Button(role: .cancel) {
                appModel.presentedError = nil
            } label: {
                Text("OK", bundle: .module)
            }
        } message: { error in
            if let recovery = error.error.recovery { Text(recovery) }
        }
        .focusedSceneValue(\.macselectAppModel, appModel)
        .focusedSceneValue(\.macselectEditor, editor)
    }

    // MARK: Rows

    private func locationRow(_ location: SidebarLocation) -> some View {
        Label {
            switch location.title {
            case .localized(let key): Text(LocalizedStringKey(key), bundle: .module)
            case .verbatim(let name): Text(name)
            }
        } icon: {
            Image(systemName: location.symbolName)
        }
        .tag(SidebarItem.location(location.url))
        .help(Text(location.url.path(percentEncoded: false)))
    }

    @ViewBuilder private func contextMenu(for collection: BackupCollection) -> some View {
        Button {
            renamingID = collection.id
        } label: {
            Text("Rename", bundle: .module)
        }
        Button {
            appearanceID = collection.id
        } label: {
            Text("Symbol and Color…", bundle: .module)
        }
        Button {
            appModel.duplicateCollection(collection.id, undoManager: undoManager, editor: editor)
        } label: {
            Text("Duplicate", bundle: .module)
        }
        Button {
            Task { await CollectionFilePanels.export(collection.id, appModel: appModel, editor: editor) }
        } label: {
            Text("Save As…", bundle: .module)
        }
        Divider()
        Button(role: .destructive) {
            appModel.deleteCollection(collection.id, undoManager: undoManager, editor: editor)
        } label: {
            Text("Delete", bundle: .module)
        }
    }

    private var newCollectionButton: some View {
        HStack {
            Button {
                let created = appModel.createCollection(undoManager: undoManager)
                renamingID = created.id
            } label: {
                Label {
                    Text("New Collection", bundle: .module)
                } icon: {
                    Image(systemName: "plus")
                }
            }
            .buttonStyle(.borderless)
            Spacer()
        }
        .padding(Spacing.small)
    }

    // MARK: Actions

    private func finishRenaming(_ id: CollectionID, name: String?) {
        guard renamingID == id else { return }
        renamingID = nil
        if let name { appModel.renameCollection(id, to: name, undoManager: undoManager, editor: editor) }
    }

    /// Adds dropped files and folders to the collection; refuses drags without file URLs.
    private func drop(_ urls: [URL], on id: CollectionID) -> Bool {
        dropTargetID = nil
        guard SidebarDrop.accepts(urls) else { return false }
        let drop = SidebarDrop(appModel: appModel)
        let editor = editor
        let undoManager = undoManager
        Task {
            await drop.receive(urls, on: id, editor: editor, undoManager: undoManager)
        }
        return true
    }

    private func isAppearancePresented(_ id: CollectionID) -> Binding<Bool> {
        Binding(
            get: { appearanceID == id },
            set: { if !$0, appearanceID == id { appearanceID = nil } })
    }

    /// Follows mounted volumes while the sidebar is visible; the stream ends with the view.
    private func observeVolumes() async {
        let events = services.volumeEvents.volumeEvents()
        mountedVolumes = await services.volumes.mountedVolumes()
        for await event in events {
            mountedVolumes = SidebarLocation.applying(event, to: mountedVolumes)
        }
    }

    // MARK: Errors

    private var isErrorPresented: Binding<Bool> {
        Binding(
            get: { appModel.presentedError != nil },
            set: { if !$0 { appModel.presentedError = nil } })
    }
}

/// Wraps `MacselectError` for `alert(isPresented:error:)`.
struct PresentedError: LocalizedError {
    let error: MacselectError

    var errorDescription: String? { String(localized: error.message) }
    var recoverySuggestion: String? { error.recovery.map { String(localized: $0) } }
}

#Preview {
    NavigationSplitView {
        SidebarView()
    } detail: {
        Text(verbatim: "")
    }
    .environment(AppModel.preview)
    .environment(EditorModel(sourceLocation: ServiceContainer.preview.paths.userHome))
    .frame(width: 600, height: 480)
}
