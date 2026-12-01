import MacselectModel
import MacselectPorts
import MacselectTestSupport
import SwiftUI

/// The "Where" popover: destinations with retention, the destination picker and the password choice.
struct WherePopover: View {
    let collection: BackupCollection
    let names: [DestinationID: String]
    /// The main window's undo manager, passed in by the window: the popover's own environment would give the
    /// popover window's manager, a separate stack from the editor's.
    let undoManager: UndoManager?

    @Environment(AppModel.self) private var appModel
    @Environment(EditorModel.self) private var editor
    @Environment(HeaderModel.self) private var header
    @Environment(\.services) private var services
    @State private var discovery = DestinationDiscovery()

    var body: some View {
        Form {
            Section {
                if collection.destinations.isEmpty {
                    Text("No destination yet. Choose one below.", bundle: .module)
                        .foregroundStyle(.secondary)
                }
                ForEach(collection.destinations) { destination in
                    DestinationRow(
                        destination: destination,
                        name: names[destination.id]
                            ?? FrameText.destinationName(destination, home: services.paths.userHome),
                        onChange: replace, onRemove: { remove(destination) })
                }
            } header: {
                Text("Destinations", bundle: .module)
            }
            AddDestinationSection(
                discovery: discovery, existing: collection.destinations, onAdd: add,
                onChooseFolder: { header.isFolderPickerPresented = true })
            PasswordChoiceSection(collection: collection, undoManager: undoManager)
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .frame(minHeight: 320, maxHeight: 640)
        .task {
            await discovery.observe(
                volumes: services.volumes, volumeEvents: services.volumeEvents, network: services.networkDiscovery)
        }
    }

    // MARK: Changes

    private func add(_ destination: Destination, credential: SecretData?) {
        guard !CollectionEditing.contains(collection.destinations, sameAs: destination) else { return }
        if let credential {
            Task { await appModel.storeNetworkCredential(credential, for: destination) }
        }
        setDestinations(
            collection.destinations + [destination],
            actionName: LocalizedStringResource("Add Destination", bundle: .macselectUI))
    }

    private func replace(_ destination: Destination) {
        let updated = collection.destinations.map { $0.id == destination.id ? destination : $0 }
        setDestinations(updated, actionName: LocalizedStringResource("Change Destination", bundle: .macselectUI))
    }

    private func remove(_ destination: Destination) {
        let remaining = collection.destinations.filter { $0.id != destination.id }
        setDestinations(remaining, actionName: LocalizedStringResource("Remove Destination", bundle: .macselectUI))
        // A drive that is no longer a destination cannot trigger runs either.
        var triggers = TriggerSettings(collection.triggers)
        triggers.removeVolumeTriggers(notIn: remaining)
        appModel.updateCollection(
            collection.id, \.triggers, to: triggers.triggers,
            actionName: LocalizedStringResource("Remove Destination", bundle: .macselectUI),
            undoManager: undoManager, editor: editor)
    }

    private func setDestinations(_ destinations: [Destination], actionName: LocalizedStringResource) {
        appModel.updateCollection(
            collection.id, \.destinations, to: destinations, actionName: actionName, undoManager: undoManager,
            editor: editor)
    }
}

#Preview {
    WherePopover(collection: SampleCollections.enpass, names: [:], undoManager: nil)
        .environment(AppModel.preview)
        .environment(EditorModel(sourceLocation: ServiceContainer.preview.paths.userHome))
        .environment(HeaderModel())
}
