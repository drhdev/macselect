import MacselectModel
import MacselectPorts
import MacselectTestSupport
import SwiftUI

/// "Options…" of the open collection (concept §6.1 principle 4: advanced options hidden, not removed):
/// image type, full image interval, file name, compression, verification and the top-level placement.
/// Every change is saved at once and undoable in the main window.
struct OptionsSheet: View {
    /// The main window's undo manager, so the steps stay undoable after the sheet closes.
    let undoManager: UndoManager?

    @Environment(AppModel.self) private var appModel
    @Environment(EditorModel.self) private var editor
    @Environment(\.services) private var services
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            if let collection = editor.collection {
                form(collection, editing: optionsEditor(for: collection))
            }
            Divider()
            HStack {
                Text("Changes are saved right away.", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Text("Done", bundle: .module)
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(Spacing.medium)
        }
        .frame(width: 480)
        .frame(minHeight: 420, idealHeight: 620)
    }

    private func optionsEditor(for collection: BackupCollection) -> CollectionOptionsEditor {
        CollectionOptionsEditor(
            collectionID: collection.id, appModel: appModel, editor: editor, undoManager: undoManager)
    }

    // MARK: Form

    private func form(_ collection: BackupCollection, editing: CollectionOptionsEditor) -> some View {
        Form {
            ImageTypeSection(action: collection.action, editing: editing)
            Section {
                FileNameTemplateField(
                    template: collection.action.fileNameTemplate, collectionName: collection.name,
                    onCommit: editing.setFileNameTemplate)
            } header: {
                Text("File Name", bundle: .module)
            } footer: {
                if collection.action.mode == .continuousSparsebundle {
                    Text(
                        "Used for the complete images. The continuous archive is always named after the collection.",
                        bundle: .module
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            qualitySection(collection.action, editing: editing)
            rootDropSection(collection.layout, editing: editing)
        }
        .formStyle(.grouped)
    }

    private func qualitySection(_ action: Action, editing: CollectionOptionsEditor) -> some View {
        Section {
            Picker(selection: Binding(get: { action.compression }, set: editing.setCompression)) {
                Text("Automatic", bundle: .module).tag(Action.Compression.automatic)
                Text("Always compress", bundle: .module).tag(Action.Compression.on)
                Text("Don’t compress", bundle: .module).tag(Action.Compression.off)
            } label: {
                Text("Compression", bundle: .module)
            }
            Picker(selection: Binding(get: { action.verification }, set: editing.setVerification)) {
                Text("Full check (recommended)", bundle: .module).tag(Action.Verification.full)
                Text("Quick check", bundle: .module).tag(Action.Verification.quick)
                Text("Don’t check", bundle: .module).tag(Action.Verification.off)
            } label: {
                Text("Check after backing up", bundle: .module)
            }
        } header: {
            Text("Compression and Check", bundle: .module)
        } footer: {
            Text(OptionsText.qualityFooter(compression: action.compression, verification: action.verification))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func rootDropSection(_ layout: MacselectModel.Layout, editing: CollectionOptionsEditor) -> some View {
        Section {
            Picker(selection: Binding(get: { layout.rootDrop }, set: editing.setRootDrop)) {
                Text("Name only", bundle: .module).tag(MacselectModel.Layout.RootDrop.flat)
                Text("Recreate the original path", bundle: .module).tag(MacselectModel.Layout.RootDrop.originalPath)
            } label: {
                Text("Items dropped onto the top level", bundle: .module)
            }
            .pickerStyle(.radioGroup)
        } header: {
            Text("Contents of the Image", bundle: .module)
        } footer: {
            Text(OptionsText.rootDropFooter(layout.rootDrop, home: services.paths.userHome))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

#Preview {
    let model = AppModel.preview
    let editor = EditorModel(sourceLocation: ServiceContainer.preview.paths.userHome)
    editor.collection = model.selectedCollection
    return OptionsSheet(undoManager: nil)
        .environment(model)
        .environment(editor)
}
