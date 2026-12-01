import SwiftUI

/// Links the keyboard focus of a pane's main list with `EditorModel.activePane` (concept §6.0, D3):
/// focusing the list (a click, or Shift-Tab into it) activates the pane, and `Tab` in the list switches to
/// the other pane, whose list then takes the focus. Shift-Tab keeps the standard key view loop, so the
/// toolbar controls stay reachable with the keyboard. Text fields (filter, search, inline rename) keep
/// `Tab`: the key is only taken while the list itself has the focus.
///
/// A pane takes the focus on activation only when the other pane's list had it, so activating the source
/// pane from its search field or a toolbar click never moves the focus away from that field.
struct PaneFocus: ViewModifier {
    let pane: EditorModel.Pane

    @Environment(EditorModel.self) private var editor
    @FocusState private var isFocused: Bool
    @FocusedValue(\.editorPaneWithFocusedList) private var paneWithFocusedList

    func body(content: Content) -> some View {
        content
            .focused($isFocused)
            .focusedValue(\.editorPaneWithFocusedList, isFocused ? pane : nil)
            .onKeyPress(.tab, phases: .down) { press in
                // Only the list itself: Tab in a text field inside it (inline rename) keeps its meaning.
                guard press.modifiers.isEmpty, isFocused, editor.renamingNodeID == nil else { return .ignored }
                editor.switchActivePane()
                return .handled
            }
            .onChange(of: isFocused) { _, focused in
                if focused { editor.activatePane(pane) }
            }
            .onChange(of: editor.activePane) { _, active in
                guard active == pane, !isFocused, let other = paneWithFocusedList, other != pane else { return }
                isFocused = true
            }
    }
}

extension FocusedValues {
    /// The pane whose main list has the keyboard focus, if any.
    @Entry var editorPaneWithFocusedList: EditorModel.Pane?
}

extension View {
    /// Makes this list the focus target of `pane`; `Tab` in it switches panes.
    func paneFocus(_ pane: EditorModel.Pane) -> some View {
        modifier(PaneFocus(pane: pane))
    }
}

#Preview {
    @Previewable @State var editor = EditorModel(sourceLocation: URL(filePath: "/Users/preview"))
    HStack {
        List {
            Text(verbatim: "Source row")
        }
        .paneFocus(.source)
        .paneHeader(.source)
        List {
            Text(verbatim: "Target row")
        }
        .paneFocus(.target)
        .paneHeader(.target)
    }
    .environment(editor)
    .frame(width: 420, height: 160)
}
