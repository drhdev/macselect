import SwiftUI

/// Tabs of the source pane (concept §6.2), shown only when more than one tab is open.
/// The active tab comes first; selecting another tab swaps it in.
struct SourceTabBar: View {
    @Environment(EditorModel.self) private var editor
    @Environment(\.services) private var services

    var body: some View {
        let home = services.paths.userHome
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.extraSmall) {
                tab(
                    title: SourcePath.name(of: editor.sourceLocation, home: home),
                    path: SourcePath.display(editor.sourceLocation, home: home), isActive: true,
                    select: {}, close: editor.closeActiveSourceTab)
                // A tab is identified by its position: several tabs may show the same folder, and
                // selecting one swaps it with the active tab in place.
                ForEach(Array(editor.sourceTabs.enumerated()), id: \.offset) { index, url in
                    tab(
                        title: SourcePath.name(of: url, home: home), path: SourcePath.display(url, home: home),
                        isActive: false, select: { editor.selectSourceTab(at: index) },
                        close: { editor.closeSourceTab(at: index) })
                }
            }
            .padding(.horizontal, Spacing.small)
        }
        .scrollIndicators(.never)
        .padding(.vertical, 2)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Tabs", bundle: .module))
    }

    private func tab(
        title: String, path: String, isActive: Bool, select: @escaping () -> Void, close: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 2) {
            Button(action: select) {
                Label {
                    Text(title).lineLimit(1)
                } icon: {
                    Image(systemName: "folder").accessibilityHidden(true)
                }
                .font(.callout)
                .padding(.horizontal, Spacing.small)
                .padding(.vertical, 2)
            }
            .buttonStyle(.borderless)
            .help(path)
            .accessibilityLabel(Text(title))
            .accessibilityValue(isActive ? Text("Active tab", bundle: .module) : Text(path))
            .accessibilityAddTraits(isActive ? .isSelected : [])

            Button(action: close) {
                Label {
                    Text("Close Tab", bundle: .module)
                } icon: {
                    Image(systemName: "xmark")
                }
                .labelStyle(.iconOnly)
                .font(.caption2)
            }
            .buttonStyle(.borderless)
            .help(Text("Close Tab", bundle: .module))
        }
        .padding(.trailing, Spacing.extraSmall)
        .background(
            isActive ? AnyShapeStyle(.selection.opacity(0.25)) : AnyShapeStyle(.quaternary.opacity(0.5)),
            in: .capsule)
    }
}

#Preview(traits: .sourceBrowser) {
    SourceTabBar()
        .frame(width: 400)
        .padding()
}
