import MacselectModel
import MacselectPorts
import QuickLook
import SwiftUI

/// Left pane of the editor (concept §6.0): a strictly read-only mini Finder with locations, tabs,
/// path bar, list or column view, Quick Look and the filter bar. Only the visible folder is loaded,
/// debounced and cancelled when the folder changes (CLAUDE.md 3a).
struct SourceBrowserView: View {
    @Environment(EditorModel.self) private var editor
    @Environment(\.services) private var services
    @State private var marks = SourceMarks()
    @State private var quickLookURL: URL?
    @State private var filterMatches: Set<URL> = []

    /// Pause before a folder is read, so quick navigation does not read every folder on the way.
    private static let loadDebounce: Duration = .milliseconds(60)
    /// Pause after typing before the search starts (CLAUDE.md 3a).
    private static let searchDebounce: Duration = .milliseconds(300)

    var body: some View {
        @Bindable var editor = editor
        let home = services.paths.userHome
        VStack(spacing: 0) {
            SourceToolbar()
            if editor.sourceTabs.count > 1 {
                SourceTabBar()
            }
            Divider()
            HSplitView {
                SourceLocationsView()
                    .frame(minWidth: 120, idealWidth: 150, maxWidth: 220)
                content(filterMatches: filterMatches)
                    .frame(minWidth: 200, maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider()
            SourceFilterBar(filter: $editor.sourceFilter, matchCount: filterMatches.count)
        }
        .quickLookPreview($quickLookURL, in: editor.selectedSourceItems.map(\.url))
        .focusedSceneValue(\.sourceQuickLookURL, $quickLookURL)
        .sheet(isPresented: $editor.isGoToFolderPresented) {
            GoToFolderSheet()
                .presentsModally()
        }
        .task(id: LoadKey(location: editor.sourceLocation, includeHidden: editor.showHiddenFiles)) {
            try? await Task.sleep(for: Self.loadDebounce)
            guard !Task.isCancelled else { return }
            await editor.loadSourceContents(using: services.fileSystem)
        }
        .task(
            id: SearchKey(
                text: editor.trimmedSourceSearchText, location: editor.sourceLocation,
                includeHidden: editor.showHiddenFiles)
        ) {
            if editor.isSourceSearchActive {
                try? await Task.sleep(for: Self.searchDebounce)
                guard !Task.isCancelled else { return }
            }
            await editor.searchSource(using: services.fileSystem)
        }
        .onChange(of: editor.collection?.id, initial: true) {
            editor.restoreSourceLocation(home: home)
        }
        .onChange(of: editor.sourceLocation) {
            editor.rememberSourceLocation(home: home)
        }
        .onChange(of: MarksKey(tree: editor.collection?.tree, resolved: editor.resolved), initial: true) {
            marks = editor.sourceMarks(home: home)
        }
        .onChange(of: editor.sourceFilter, initial: true) { updateFilterMatches() }
        .onChange(of: editor.sourceContents) { updateFilterMatches() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Source – this Mac", bundle: .module))
        .paneActivityValue(.source)
    }

    private func updateFilterMatches() {
        let filter = editor.sourceFilter
        let matches = filter.isActive ? editor.sourceFilterMatches(filter, now: services.clock.now) : []
        if matches != filterMatches { filterMatches = matches }
    }

    @ViewBuilder private func content(filterMatches: Set<URL>) -> some View {
        if let error = editor.sourceError {
            ContentUnavailableView {
                Label {
                    Text(error.message)
                } icon: {
                    Image(systemName: StatusLevel.warning.symbolName)
                }
            } description: {
                if let recovery = error.recovery { Text(recovery) }
            } actions: {
                Button {
                    editor.goToEnclosingSourceFolder()
                } label: {
                    Text("Enclosing Folder", bundle: .module)
                }
                .disabled(SourcePath.parent(of: editor.sourceLocation) == nil)
            }
        } else if editor.isSourceSearchActive {
            SourceSearchResultsView(marks: marks)
        } else {
            switch editor.sourceViewStyle {
            case .list:
                SourceListView(marks: marks, filterMatches: filterMatches, quickLookURL: $quickLookURL)
            case .columns:
                SourceColumnsView(marks: marks, filterMatches: filterMatches, quickLookURL: $quickLookURL)
            }
        }
    }

    private struct LoadKey: Hashable {
        var location: URL
        var includeHidden: Bool
    }

    private struct SearchKey: Hashable {
        var text: String
        var location: URL
        var includeHidden: Bool
    }

    private struct MarksKey: Equatable {
        var tree: [TreeNode]?
        var resolved: ResolvedCollection?
    }
}

#Preview("Source", traits: .sourceBrowser) {
    SourceBrowserView()
        .frame(width: 720, height: 460)
}

#Preview("Source – dark, columns", traits: .sourceBrowser) {
    @Previewable @Environment(EditorModel.self) var editor
    SourceBrowserView()
        .onAppear { editor.sourceViewStyle = .columns }
        .frame(width: 820, height: 460)
        .preferredColorScheme(.dark)
}
