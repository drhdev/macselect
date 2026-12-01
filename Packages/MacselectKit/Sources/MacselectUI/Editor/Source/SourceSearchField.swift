import SwiftUI

/// Search field of the source toolbar (concept §6.0): searches the visible folder and its subfolders by name.
/// Esc clears it; focusing it activates the source pane. The search itself runs debounced in
/// `SourceBrowserView`.
struct SourceSearchField: View {
    @Environment(EditorModel.self) private var editor
    @FocusState private var isFocused: Bool

    var body: some View {
        @Bindable var editor = editor
        HStack(spacing: Spacing.extraSmall) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField(text: $editor.sourceSearchText) {
                Text("Search", bundle: .module)
            }
            .editsText()
            .textFieldStyle(.plain)
            .focused($isFocused)
            .onExitCommand { editor.clearSourceSearch() }
            .accessibilityLabel(Text("Search in this folder and its subfolders", bundle: .module))
            if !editor.sourceSearchText.isEmpty {
                Button {
                    editor.clearSourceSearch()
                } label: {
                    Label {
                        Text("Clear Search", bundle: .module)
                    } icon: {
                        Image(systemName: "xmark.circle.fill")
                    }
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .help(Text("Clear Search (Esc)", bundle: .module))
            }
        }
        .padding(.horizontal, Spacing.extraSmall + 2)
        .padding(.vertical, 3)
        .background(.background, in: RoundedRectangle(cornerRadius: 6))
        .overlay {
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(isFocused ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.separator))
                .accessibilityHidden(true)
        }
        .help(Text("Search in this folder and its subfolders", bundle: .module))
        .onChange(of: isFocused) { _, focused in
            if focused { editor.activatePane(.source) }
        }
    }
}

#Preview(traits: .sourceBrowser) {
    SourceSearchField()
        .frame(width: 200)
        .padding()
}

#Preview("Dark", traits: .sourceBrowser) {
    @Previewable @Environment(EditorModel.self) var editor
    SourceSearchField()
        .onAppear { editor.sourceSearchText = "Vault" }
        .frame(width: 200)
        .padding()
        .preferredColorScheme(.dark)
}
