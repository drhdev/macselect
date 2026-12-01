import MacselectModel
import SwiftUI

/// Menu bar commands of the main window. Every action of the frame is in a menu with its shortcut (HIG);
/// standard shortcuts (⌘N, ⌘W, ⌘Z, ⌘,, ⌘F, ⌘?) keep their meaning. The window publishes its models
/// through focused values, so the commands act on the frontmost window.
struct MacselectCommands: Commands {
    @FocusedValue(\.macselectAppModel) private var appModel
    @FocusedValue(\.macselectEditor) private var editor
    @FocusedValue(\.headerModel) private var header
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        SidebarCommands()
        InspectorCommands()
        ToolbarCommands()

        CommandGroup(after: .newItem) {
            Button {
                appModel?.createCollection(undoManager: editor?.undoManager)
            } label: {
                Text("New Collection", bundle: .module)
            }
            .keyboardShortcut("n", modifiers: [.command, .option])
            .disabled(appModel == nil)

            Button {
                if let appModel, let id = appModel.selectedCollectionID {
                    appModel.duplicateCollection(id, undoManager: editor?.undoManager, editor: editor)
                }
            } label: {
                Text("Duplicate Collection", bundle: .module)
            }
            .keyboardShortcut("d", modifiers: .command)
            .disabled(selectedCollection == nil)

            Divider()

            Button {
                if let appModel {
                    Task {
                        await CollectionFilePanels.importCollection(
                            appModel: appModel, undoManager: editor?.undoManager)
                    }
                }
            } label: {
                Text("Import Collection…", bundle: .module)
            }
            .keyboardShortcut("o", modifiers: .command)
            .disabled(appModel == nil)

            Button {
                if let appModel, let id = appModel.selectedCollectionID {
                    Task { await CollectionFilePanels.export(id, appModel: appModel, editor: editor) }
                }
            } label: {
                Text("Save As…", bundle: .module)
            }
            .disabled(selectedCollection == nil)

            Divider()

            Button {
                if let appModel, let id = appModel.selectedCollectionID {
                    appModel.deleteCollection(id, undoManager: editor?.undoManager, editor: editor)
                }
            } label: {
                Text("Delete Collection", bundle: .module)
            }
            .disabled(selectedCollection == nil)
        }

        CommandGroup(after: .sidebar) {
            Picker(selection: splitOrientation) {
                Text("Panes Side by Side", bundle: .module).tag(AppSettings.SplitOrientation.sideBySide)
                Text("Panes Stacked", bundle: .module).tag(AppSettings.SplitOrientation.stacked)
            } label: {
                Text("Pane Layout", bundle: .module)
            }
            .disabled(editor == nil)

            Toggle(isOn: showHiddenFiles) {
                Text("Show Hidden Files", bundle: .module)
            }
            .disabled(editor == nil)

            Button {
                editor?.isGoToFolderPresented = true
            } label: {
                Text("Go to Folder…", bundle: .module)
            }
            .disabled(editor?.collection == nil)
            Divider()
        }

        CommandMenu(Text("Backup", bundle: .module)) {
            Button {
                if let appModel, let header, let collection = editor?.collection {
                    header.backUpNow(collection, appModel: appModel)
                }
            } label: {
                Text("Back Up Now", bundle: .module)
            }
            .keyboardShortcut("b", modifiers: .command)
            .disabled(header == nil || !canBackUp)

            Button {
                if let appModel, let id = editor?.collection?.id { appModel.cancelRun(for: id) }
            } label: {
                Text("Cancel Backup", bundle: .module)
            }
            .keyboardShortcut(".", modifiers: .command)
            .disabled(!isRunning)

            Divider()

            Button {
                header?.isWherePresented = true
            } label: {
                Text("Destinations…", bundle: .module)
            }
            .keyboardShortcut("1", modifiers: [.command, .option])
            .disabled(header == nil)

            Button {
                header?.isWhenPresented = true
            } label: {
                Text("Schedule…", bundle: .module)
            }
            .keyboardShortcut("2", modifiers: [.command, .option])
            .disabled(header == nil)

            Button {
                openWindow(id: WindowID.history)
            } label: {
                Text("Show History", bundle: .module)
            }
            .keyboardShortcut("y", modifiers: .command)
        }
    }

    // MARK: State

    private var selectedCollection: BackupCollection? { appModel?.selectedCollection }

    private var canBackUp: Bool {
        guard let appModel else { return false }
        return HeaderModel.canBackUp(editor?.collection, appModel: appModel)
    }

    private var isRunning: Bool {
        guard let appModel, let id = editor?.collection?.id else { return false }
        return appModel.runState(for: id).isRunning
    }

    private var splitOrientation: Binding<AppSettings.SplitOrientation> {
        Binding(
            get: { editor?.splitOrientation ?? .sideBySide },
            set: { orientation in
                if let editor { appModel?.setSplitOrientation(orientation, editor: editor) }
            })
    }

    private var showHiddenFiles: Binding<Bool> {
        Binding(
            get: { editor?.showHiddenFiles ?? false },
            set: { editor?.showHiddenFiles = $0 })
    }
}
