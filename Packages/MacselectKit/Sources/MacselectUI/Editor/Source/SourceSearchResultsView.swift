import MacselectModel
import MacselectPorts
import SwiftUI

/// Search results in place of the folder contents (concept §6.0): name, marker and the folder below the
/// searched one. Rows can be dragged into the image or added with ⌘→; Return or a double click shows the
/// result in its folder. Esc ends the search.
struct SourceSearchResultsView: View {
    @Environment(EditorModel.self) private var editor
    @Environment(\.services) private var services
    let marks: SourceMarks

    var body: some View {
        @Bindable var editor = editor
        let home = services.paths.userHome
        VStack(spacing: 0) {
            List(selection: $editor.sourceSelection) {
                ForEach(editor.sourceSearchResults) { item in
                    let folder = editor.searchResultFolder(of: item, home: home)
                    VStack(alignment: .leading, spacing: 0) {
                        SourceItemLabel(
                            item: item, mark: marks.mark(for: item.url), isFilterMatch: false,
                            isLinked: editor.isHighlightedInSource(item.url))
                        Text(verbatim: folder)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.head)
                            .padding(.leading, 18 + Spacing.small)
                            .accessibilityLabel(
                                Text("In \(folder)", bundle: .module))
                    }
                    .accessibilityElement(children: .combine)
                    .draggable(item.url)
                    .tag(item.url)
                }
            }
            .contextMenu(forSelectionType: URL.self) { urls in
                if let url = urls.first, urls.count == 1 {
                    Button {
                        editor.revealSearchResult(url)
                    } label: {
                        Text("Show in Enclosing Folder", bundle: .module)
                    }
                }
            } primaryAction: { urls in
                guard let url = urls.first, urls.count == 1 else { return }
                editor.revealSearchResult(url)
            }
            .onExitCommand { editor.clearSourceSearch() }
            .paneFocus(.source)
            .overlay {
                if editor.sourceSearchResults.isEmpty, !editor.isSearchingSource {
                    ContentUnavailableView.search(text: editor.trimmedSourceSearchText)
                }
            }
            .accessibilityLabel(Text("Search results", bundle: .module))
            Divider()
            status
        }
    }

    private var status: some View {
        HStack(spacing: Spacing.small) {
            if editor.isSearchingSource {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityHidden(true)
                Text("Searching…", bundle: .module)
            } else if editor.isSourceSearchCapped {
                Text("Showing the first \(EditorModel.sourceSearchResultLimit) matches", bundle: .module)
            } else {
                Text("^[\(editor.sourceSearchResults.count) match](inflect: true)", bundle: .module)
            }
            Spacer(minLength: 0)
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .padding(.horizontal, Spacing.small)
        .padding(.vertical, Spacing.extraSmall)
        .accessibilityElement(children: .combine)
    }
}

#Preview(traits: .sourceBrowser) {
    @Previewable @Environment(EditorModel.self) var editor
    @Previewable @Environment(\.services) var services
    SourceSearchResultsView(marks: SourceMarks())
        .task {
            editor.navigateSource(to: services.paths.userHome)
            editor.sourceSearchText = "e"
            await editor.searchSource(using: services.fileSystem)
        }
        .frame(width: 420, height: 320)
}

#Preview("No results, dark", traits: .sourceBrowser) {
    @Previewable @Environment(EditorModel.self) var editor
    @Previewable @Environment(\.services) var services
    SourceSearchResultsView(marks: SourceMarks())
        .task {
            editor.sourceSearchText = "nothing like this"
            await editor.searchSource(using: services.fileSystem)
        }
        .frame(width: 420, height: 320)
        .preferredColorScheme(.dark)
}
