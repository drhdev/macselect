import MacselectModel
import MacselectPorts
import SwiftUI

/// Column view: the two enclosing folders plus the visible folder. Each column loads only its own folder
/// while it is shown; choosing a folder in a column opens it.
struct SourceColumnsView: View {
    @Environment(EditorModel.self) private var editor
    let marks: SourceMarks
    let filterMatches: Set<URL>
    @Binding var quickLookURL: URL?

    /// Enclosing folders shown as columns before the visible one.
    private static let ancestorColumnCount = 2

    var body: some View {
        @Bindable var editor = editor
        let components = editor.sourcePathComponents
        let ancestors = Array(components.dropLast().suffix(Self.ancestorColumnCount))
        HStack(spacing: 0) {
            ForEach(ancestors, id: \.self) { folder in
                SourceAncestorColumn(
                    folder: folder, openChild: components.first { SourcePath.parent(of: $0) == folder }, marks: marks)
                Divider()
            }
            List(selection: $editor.sourceSelection) {
                ForEach(editor.sourceContents) { item in
                    SourceItemLabel(
                        item: item, mark: marks.mark(for: item.url), isFilterMatch: filterMatches.contains(item.url),
                        isLinked: editor.isHighlightedInSource(item.url)
                    )
                    .draggable(item.url)
                    .tag(item.url)
                }
            }
            .contextMenu(forSelectionType: URL.self) { urls in
                SourceContextMenu(urls: urls, quickLookURL: $quickLookURL)
            } primaryAction: { urls in
                if let url = editor.activateSourceItems(urls) { quickLookURL = url }
            }
            .onKeyPress(.space) {
                quickLookURL = quickLookURL == nil ? editor.selectedSourceItems.first?.url : nil
                return .handled
            }
            .paneFocus(.source)
            .frame(minWidth: 160, maxWidth: .infinity)
            .accessibilityLabel(Text("Source folder contents", bundle: .module))
        }
    }
}

/// One enclosing folder as a column. Its contents live only as long as the column is visible.
private struct SourceAncestorColumn: View {
    @Environment(EditorModel.self) private var editor
    @Environment(\.services) private var services
    let folder: URL
    let openChild: URL?
    let marks: SourceMarks
    @State private var items: [FileItem] = []

    var body: some View {
        let selection = Binding<URL?>(
            get: { items.first { SourcePath.key($0.url) == openChild.map(SourcePath.key) }?.url },
            set: { url in
                guard let url, let item = items.first(where: { $0.url == url }) else { return }
                if item.isDirectory && !item.isPackage {
                    editor.navigateSource(to: url)
                } else if let parent = SourcePath.parent(of: url) {
                    editor.navigateSource(to: parent, selecting: [url])
                }
            })
        List(selection: selection) {
            ForEach(items) { item in
                SourceItemLabel(item: item, mark: marks.mark(for: item.url), isFilterMatch: false, isLinked: false)
                    .draggable(item.url)
                    .tag(item.url)
            }
        }
        // A click into any column activates the source pane, and Tab moves on to the target pane.
        .paneFocus(.source, takesFocusOnActivation: false)
        .frame(minWidth: 140, idealWidth: 180, maxWidth: 240)
        .task(id: LoadKey(folder: folder, includeHidden: editor.showHiddenFiles)) {
            do {
                let loaded = try await services.fileSystem.contentsOfDirectory(
                    at: folder, includeHidden: editor.showHiddenFiles)
                if !Task.isCancelled { items = loaded }
            } catch {
                if !Task.isCancelled { items = [] }
            }
        }
        .accessibilityLabel(
            Text("Contents of \(SourcePath.name(of: folder, home: services.paths.userHome))", bundle: .module))
    }

    private struct LoadKey: Hashable {
        var folder: URL
        var includeHidden: Bool
    }
}

#Preview(traits: .sourceBrowser) {
    @Previewable @State var quickLookURL: URL?
    @Previewable @Environment(EditorModel.self) var editor
    @Previewable @Environment(\.services) var services
    SourceColumnsView(marks: SourceMarks(), filterMatches: [], quickLookURL: $quickLookURL)
        .task { await editor.loadSourceContents(using: services.fileSystem) }
        .frame(width: 640, height: 300)
}
