import SwiftUI

/// Narrow toolbar of the source pane: back/forward, path bar, search, view style, hidden files, "Go to
/// Folder" and new tab. Every action has a shortcut or is reachable with Shift-Tab from the list (`Tab` in
/// the list switches panes). It is the pane's header, tinted while the source pane is active (D3).
struct SourceToolbar: View {
    @Environment(EditorModel.self) private var editor

    var body: some View {
        @Bindable var editor = editor
        HStack(spacing: Spacing.small) {
            ControlGroup {
                Button {
                    editor.goBackInSource()
                } label: {
                    iconLabel(LocalizedStringResource("Back", bundle: .macselectUI), "chevron.backward")
                }
                .keyboardShortcut("[", modifiers: .command)
                .disabled(!editor.canGoBackInSource)
                .help(Text("Back (⌘[)", bundle: .module))

                Button {
                    editor.goForwardInSource()
                } label: {
                    iconLabel(LocalizedStringResource("Forward", bundle: .macselectUI), "chevron.forward")
                }
                .keyboardShortcut("]", modifiers: .command)
                .disabled(!editor.canGoForwardInSource)
                .help(Text("Forward (⌘])", bundle: .module))

                Button {
                    editor.goToEnclosingSourceFolder()
                } label: {
                    iconLabel(LocalizedStringResource("Enclosing Folder", bundle: .macselectUI), "arrow.up")
                }
                .keyboardShortcut(.upArrow, modifiers: .command)
                .disabled(SourcePath.parent(of: editor.sourceLocation) == nil)
                .help(Text("Enclosing Folder (⌘↑)", bundle: .module))
            }
            .labelStyle(.iconOnly)
            .fixedSize()

            SourcePathBar()
                .frame(maxWidth: .infinity, alignment: .leading)

            SourceSearchField()
                .frame(minWidth: 90, idealWidth: 160, maxWidth: 200)

            Picker(selection: $editor.sourceViewStyle) {
                iconLabel(LocalizedStringResource("List", bundle: .macselectUI), "list.bullet")
                    .tag(EditorModel.SourceViewStyle.list)
                iconLabel(LocalizedStringResource("Columns", bundle: .macselectUI), "rectangle.split.3x1")
                    .tag(EditorModel.SourceViewStyle.columns)
            } label: {
                Text("View", bundle: .module)
            }
            .pickerStyle(.segmented)
            .labelStyle(.iconOnly)
            .labelsHidden()
            .fixedSize()
            .help(Text("Show as list or columns", bundle: .module))

            Toggle(isOn: $editor.showHiddenFiles) {
                iconLabel(LocalizedStringResource("Hidden Files", bundle: .macselectUI), "eye")
            }
            .toggleStyle(.button)
            .labelStyle(.iconOnly)
            .keyboardShortcut(".", modifiers: [.command, .shift])
            .help(Text("Show hidden files (⌘⇧.)", bundle: .module))

            Button {
                editor.isGoToFolderPresented = true
            } label: {
                iconLabel(LocalizedStringResource("Go to Folder…", bundle: .macselectUI), "arrow.right.circle")
            }
            .labelStyle(.iconOnly)
            .keyboardShortcut("g", modifiers: [.command, .shift])
            .help(Text("Go to Folder… (⌘⇧G)", bundle: .module))

            Button {
                editor.openSourceTab()
            } label: {
                iconLabel(LocalizedStringResource("New Tab", bundle: .macselectUI), "plus.square.on.square")
            }
            .labelStyle(.iconOnly)
            .keyboardShortcut("t", modifiers: .command)
            .help(Text("New Tab (⌘T)", bundle: .module))
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, Spacing.small)
        .padding(.vertical, Spacing.extraSmall)
        .paneHeader(.source)
    }

    private func iconLabel(_ title: LocalizedStringResource, _ symbolName: String) -> some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: symbolName)
        }
    }
}

#Preview(traits: .sourceBrowser) {
    SourceToolbar()
        .frame(width: 520)
}
