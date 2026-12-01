import MacselectModel
import MacselectPorts
import MacselectTestSupport
import SwiftUI
import UniformTypeIdentifiers

/// Header of the main window: collection name, the chips "Where", "When" and "History" with their popovers,
/// "Options…", "Back Up Now" and the run progress (concept §6.0, §6.1 principle 4). Also contributes the
/// window's toolbar.
struct HeaderBar: View {
    @Environment(AppModel.self) private var appModel
    @Environment(EditorModel.self) private var editor
    @Environment(\.services) private var services
    @Environment(\.undoManager) private var undoManager
    @Environment(\.locale) private var locale
    @State private var header = HeaderModel()
    @State private var destinationNames: [DestinationID: String] = [:]

    var body: some View {
        @Bindable var header = header
        Group {
            if let collection = editor.collection {
                content(collection)
                    .task(id: collection.destinations) {
                        await loadDestinationNames(collection.destinations)
                    }
                    .task(id: collection.id) {
                        if appModel.runState(for: collection.id).lastRecord == nil {
                            await appModel.refreshLastRecord(for: collection.id)
                        }
                    }
                    .sheet(item: $header.passwordPromptCollection) { prompting in
                        RunPasswordPrompt(collection: prompting)
                            .presentsModally()
                    }
                    .sheet(isPresented: $header.isOptionsPresented) {
                        OptionsSheet(undoManager: undoManager)
                            .environment(appModel)
                            .environment(editor)
                            .presentsModally()
                    }
                    // The tree view resolves again only when the tree changes; the top-level placement
                    // (also on undo) changes the preview as well.
                    .onChange(of: collection.layout) {
                        editor.collectionDidChange(appModel: appModel, services: services)
                    }
                    .fileImporter(isPresented: $header.isFolderPickerPresented, allowedContentTypes: [.folder]) {
                        result in
                        if case .success(let url) = result { addFolder(url, to: collection.id) }
                    }
            }
        }
        .padding(.horizontal, Spacing.medium)
        .padding(.vertical, Spacing.small)
        .environment(header)
        .focusedSceneValue(\.headerModel, header)
        .toolbar { toolbarContent }
    }

    // MARK: Content

    private func content(_ collection: BackupCollection) -> some View {
        @Bindable var header = header
        let runState = appModel.runState(for: collection.id)
        return HStack(spacing: Spacing.small) {
            CollectionIcon(collection)
                .font(.title3)
            CollectionNameField(collection: collection) { name in
                appModel.renameCollection(collection.id, to: name, undoManager: undoManager, editor: editor)
            }
            .layoutPriority(1)

            Chip(
                LocalizedStringResource("Where", bundle: .macselectUI), value: whereValue(collection),
                symbolName: "externaldrive"
            ) {
                header.isWherePresented.toggle()
            }
            .popover(isPresented: $header.isWherePresented, arrowEdge: .bottom) {
                WherePopover(collection: collection, names: destinationNames, undoManager: undoManager)
                    .environment(header)
            }

            Chip(
                LocalizedStringResource("When", bundle: .macselectUI),
                value: FrameText.whenSummary(
                    TriggerSettings(collection.triggers), calendar: services.clock.calendar, locale: locale),
                symbolName: "clock"
            ) {
                header.isWhenPresented.toggle()
            }
            .popover(isPresented: $header.isWhenPresented, arrowEdge: .bottom) {
                WhenPopover(collection: collection, names: destinationNames, undoManager: undoManager)
            }

            Chip(
                LocalizedStringResource("History", bundle: .macselectUI), value: historyValue(runState),
                symbolName: "clock.arrow.circlepath"
            ) {
                header.isHistoryPresented.toggle()
            }
            .popover(isPresented: $header.isHistoryPresented, arrowEdge: .bottom) {
                HistoryPopover(collection: collection)
            }

            optionsButton

            Spacer(minLength: Spacing.small)

            if runState.progress != nil {
                RunProgressView(runState: runState)
            }
            if !runState.isRunning {
                backUpButton(collection)
            }
        }
    }

    private var optionsButton: some View {
        Button {
            header.isOptionsPresented = true
        } label: {
            Label {
                Text("Options…", bundle: .module)
            } icon: {
                Image(systemName: "slider.horizontal.3")
            }
        }
        .buttonStyle(.borderless)
        .help(Text("Image type, file name, compression and check", bundle: .module))
    }

    private func backUpButton(_ collection: BackupCollection) -> some View {
        Button {
            header.backUpNow(collection, appModel: appModel)
        } label: {
            Label {
                Text("Back Up Now", bundle: .module)
            } icon: {
                Image(systemName: "play.fill")
            }
        }
        .buttonStyle(.borderedProminent)
        .disabled(collection.destinations.isEmpty)
        .help(
            collection.destinations.isEmpty
                ? Text("Choose a destination under “Where” first.", bundle: .module)
                : Text("Back up this collection now (⌘B).", bundle: .module))
    }

    // MARK: Toolbar

    @ToolbarContentBuilder private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                let next: AppSettings.SplitOrientation = editor.splitOrientation == .sideBySide ? .stacked : .sideBySide
                appModel.setSplitOrientation(next, editor: editor)
            } label: {
                Label {
                    editor.splitOrientation == .sideBySide
                        ? Text("Stack Panes", bundle: .module) : Text("Panes Side by Side", bundle: .module)
                } icon: {
                    Image(
                        systemName: editor.splitOrientation == .sideBySide
                            ? "rectangle.split.1x2" : "rectangle.split.2x1")
                }
            }
            .help(Text("Switch between side by side and stacked panes", bundle: .module))

            Button {
                editor.isInspectorPresented.toggle()
            } label: {
                Label {
                    Text("Inspector", bundle: .module)
                } icon: {
                    Image(systemName: "sidebar.trailing")
                }
            }
            .help(Text("Show or hide the inspector", bundle: .module))
        }
    }

    // MARK: Values

    private func whereValue(_ collection: BackupCollection) -> String {
        let names = collection.destinations.map {
            destinationNames[$0.id] ?? FrameText.destinationName($0, home: services.paths.userHome)
        }
        return FrameText.whereSummary(names, locale: locale)
    }

    private func historyValue(_ runState: RunState) -> String? {
        guard let record = runState.lastRecord else { return nil }
        let outcome = String(localized: record.outcome.label)
        return "\(record.finishedAt.formatted(.relative(presentation: .named))) · \(outcome)"
    }

    // MARK: Actions

    private func loadDestinationNames(_ destinations: [Destination]) async {
        var names: [DestinationID: String] = [:]
        for destination in destinations {
            if Task.isCancelled { return }
            names[destination.id] = await services.destinations.displayName(of: destination)
        }
        destinationNames = names
    }

    private func addFolder(_ url: URL, to id: CollectionID) {
        Task {
            let bookmark = try? await services.bookmarks.makeBookmark(for: url)
            let destination = Destination(
                kind: .localFolder(SourceRef(url: url, home: services.paths.userHome, bookmark: bookmark)))
            guard let current = appModel.collections.first(where: { $0.id == id }) else { return }
            let destinations = appModel.currentCopy(of: current, editor: editor).destinations
            guard !CollectionEditing.contains(destinations, sameAs: destination) else { return }
            appModel.updateCollection(
                id, \.destinations, to: destinations + [destination],
                actionName: LocalizedStringResource("Add Destination", bundle: .macselectUI), undoManager: undoManager,
                editor: editor)
        }
    }
}

#Preview {
    let model = AppModel.preview
    let editor = EditorModel(sourceLocation: ServiceContainer.preview.paths.userHome)
    editor.collection = model.selectedCollection
    return VStack(spacing: 0) {
        HeaderBar()
        Divider()
        Spacer()
    }
    .environment(model)
    .environment(editor)
    .frame(width: 900, height: 200)
}
