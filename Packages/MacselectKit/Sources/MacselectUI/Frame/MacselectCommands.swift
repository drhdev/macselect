import MacselectModel
import SwiftUI

/// Menu bar commands of the main window. Every action of the frame and the editor is in a menu with its
/// shortcut (HIG, concept §6.2); standard shortcuts (⌘N, ⌘W, ⌘Z, ⌘,, ⌘F, ⌘?) keep their meaning. The window
/// publishes its models through focused values, so the commands act on the frontmost window. Editor
/// availability and forwarding live in `EditorCommandActions`.
struct MacselectCommands: Commands {
    @FocusedValue(\.macselectAppModel) private var appModel
    @FocusedValue(\.macselectEditor) private var editor
    @FocusedValue(\.headerModel) private var header
    @FocusedValue(\.sourceQuickLookURL) private var quickLookURL
    @FocusedValue(\.isEditingText) private var isEditingText
    @FocusedValue(\.isModalPresented) private var isModalPresented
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
                actions?.createFolder()
            } label: {
                Text("New Folder", bundle: .module)
            }
            .keyboardShortcut("n", modifiers: [.command, .shift])
            .disabled(actions?.canCreateFolder != true)

            Button {
                actions?.newTab()
            } label: {
                Text("New Tab", bundle: .module)
            }
            .keyboardShortcut("t", modifiers: .command)
            .disabled(actions?.canUseSourcePane != true)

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

            editorItemCommands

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
            .keyboardShortcut(".", modifiers: [.command, .shift])
            .disabled(actions?.canUseSourcePane != true)
            Divider()
        }

        CommandMenu(Text("menu.go", bundle: .module)) {
            goCommands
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
            // ⌘Y is Quick Look, as in the Finder.
            .keyboardShortcut("h", modifiers: [.command, .shift])
        }
    }

    // MARK: Editor

    /// Quick Look and the commands for the selected entry of the tree (File menu, as in the Finder).
    @ViewBuilder private var editorItemCommands: some View {
        Button {
            actions?.toggleQuickLook(quickLookURL)
        } label: {
            Text("Quick Look", bundle: .module)
        }
        .keyboardShortcut("y", modifiers: .command)
        .disabled(actions?.canQuickLook(quickLookURL) != true)

        Button {
            actions?.addSelection()
        } label: {
            Text("Add to Collection", bundle: .module)
        }
        .keyboardShortcut(.rightArrow, modifiers: .command)
        .disabled(arrowShortcutsBlocked || actions?.canAddSelection != true)

        Button {
            actions?.rename()
        } label: {
            Text("Rename", bundle: .module)
        }
        .disabled(actions?.canRename != true)

        Button {
            actions?.reassign()
        } label: {
            Text("Reassign…", bundle: .module)
        }
        .disabled(actions?.canReassign != true)
    }

    /// The Go menu: navigation in the source pane and between the panes.
    @ViewBuilder private var goCommands: some View {
        Button {
            editor?.goBackInSource()
        } label: {
            Text("Back", bundle: .module)
        }
        .keyboardShortcut("[", modifiers: .command)
        .disabled(actions?.canGoBack != true)

        Button {
            editor?.goForwardInSource()
        } label: {
            Text("Forward", bundle: .module)
        }
        .keyboardShortcut("]", modifiers: .command)
        .disabled(actions?.canGoForward != true)

        Button {
            editor?.goToEnclosingSourceFolder()
        } label: {
            Text("Enclosing Folder", bundle: .module)
        }
        .keyboardShortcut(.upArrow, modifiers: .command)
        .disabled(arrowShortcutsBlocked || actions?.canGoToEnclosingFolder != true)

        Divider()

        Button {
            actions?.showInSource()
        } label: {
            Text("Show in Source", bundle: .module)
        }
        .keyboardShortcut(.leftArrow, modifiers: .command)
        .disabled(arrowShortcutsBlocked || actions?.canShowInSource != true)

        Button {
            actions?.showInTarget()
        } label: {
            Text("Show in Target", bundle: .module)
        }
        .keyboardShortcut(.rightArrow, modifiers: [.command, .option])
        .disabled(arrowShortcutsBlocked || actions?.canShowInTarget != true)

        Divider()

        Button {
            actions?.goToFolder()
        } label: {
            Text("Go to Folder…", bundle: .module)
        }
        .keyboardShortcut("g", modifiers: [.command, .shift])
        .disabled(actions?.canUseSourcePane != true)
    }

    // MARK: State

    private var actions: EditorCommandActions? {
        guard let editor, let appModel else { return nil }
        return EditorCommandActions(editor: editor, appModel: appModel)
    }

    private var selectedCollection: BackupCollection? { appModel?.selectedCollection }

    /// The arrow keys belong to a focused text field or an open sheet (see `TextEditingShortcutGate`).
    private var arrowShortcutsBlocked: Bool {
        TextEditingShortcutGate.blocksArrowShortcuts(
            isEditingText: isEditingText == true, isModalPresented: isModalPresented == true, header: header,
            editor: editor)
    }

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
