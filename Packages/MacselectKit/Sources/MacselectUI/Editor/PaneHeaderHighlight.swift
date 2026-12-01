import SwiftUI

/// Tints the header of the active pane subtly with the system accent color and draws an accent line under
/// it, so the state is not shown by a hue alone (concept §6.0, D3). Clicking the header activates its pane.
/// The change is not animated, so Reduce Motion needs no special case.
struct PaneHeaderHighlight: ViewModifier {
    let pane: EditorModel.Pane

    @Environment(EditorModel.self) private var editor
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let isActive = editor.isActivePane(pane)
        content
            .background {
                if isActive {
                    Color.accentColor.opacity(contrast == .increased ? 0.22 : 0.09)
                        .accessibilityHidden(true)
                }
            }
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(isActive ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.clear))
                    .frame(height: 2)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
            .simultaneousGesture(
                TapGesture().onEnded { editor.activatePane(pane) }
            )
    }
}

/// The VoiceOver value of a pane: says whether it is the active one.
struct PaneActivityValue: ViewModifier {
    let pane: EditorModel.Pane

    @Environment(EditorModel.self) private var editor

    func body(content: Content) -> some View {
        content
            .accessibilityValue(
                editor.isActivePane(pane)
                    ? Text("Active pane", bundle: .module) : Text("Inactive pane", bundle: .module))
    }
}

extension View {
    /// Marks this view as the header of `pane`: tinted while the pane is active, activates it on click.
    func paneHeader(_ pane: EditorModel.Pane) -> some View {
        modifier(PaneHeaderHighlight(pane: pane))
    }

    /// Adds whether `pane` is active to the VoiceOver value of this view, the pane's container.
    func paneActivityValue(_ pane: EditorModel.Pane) -> some View {
        modifier(PaneActivityValue(pane: pane))
    }
}

#Preview("Active and inactive header") {
    let editor = EditorModel(sourceLocation: URL(filePath: "/Users/preview"))
    VStack(spacing: Spacing.medium) {
        Text(verbatim: "Source").padding(Spacing.small).frame(maxWidth: .infinity).paneHeader(.source)
        Text(verbatim: "Target").padding(Spacing.small).frame(maxWidth: .infinity).paneHeader(.target)
    }
    .environment(editor)
    .frame(width: 320)
    .padding()
}

#Preview("Dark") {
    let editor = EditorModel(sourceLocation: URL(filePath: "/Users/preview"))
    VStack(spacing: Spacing.medium) {
        Text(verbatim: "Source").padding(Spacing.small).frame(maxWidth: .infinity).paneHeader(.source)
        Text(verbatim: "Target").padding(Spacing.small).frame(maxWidth: .infinity).paneHeader(.target)
    }
    .environment(editor)
    .frame(width: 320)
    .padding()
    .preferredColorScheme(.dark)
}
