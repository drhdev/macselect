import MacselectModel
import MacselectPorts
import SwiftUI

/// List view of the visible folder: name, date modified, size. Return or a double click opens a folder,
/// the space bar shows Quick Look, rows can be dragged into the image contents.
struct SourceListView: View {
    @Environment(EditorModel.self) private var editor
    let marks: SourceMarks
    let filterMatches: Set<URL>
    @Binding var quickLookURL: URL?

    var body: some View {
        @Bindable var editor = editor
        Table(of: FileItem.self, selection: $editor.sourceSelection) {
            TableColumn(Text("Name", bundle: .module)) { item in
                SourceItemLabel(
                    item: item, mark: marks.mark(for: item.url), isFilterMatch: filterMatches.contains(item.url),
                    isLinked: editor.isHighlightedInSource(item.url))
            }
            .width(min: 160, ideal: 260)
            TableColumn(Text("Date Modified", bundle: .module)) { item in
                Text(item.modificationDate?.formatted(date: .abbreviated, time: .shortened) ?? "")
                    .foregroundStyle(.secondary)
            }
            .width(min: 80, ideal: 140)
            TableColumn(Text("Size", bundle: .module)) { item in
                Group {
                    if item.isDirectory && !item.isPackage {
                        Text(verbatim: "--")
                            .accessibilityLabel(Text("Folder", bundle: .module))
                    } else {
                        Text(item.size.formatted(.byteCount(style: .file)))
                    }
                }
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(min: 50, ideal: 70)
        } rows: {
            ForEach(editor.sourceContents) { item in
                TableRow(item)
                    .draggable(item.url)
            }
        }
        .contextMenu(forSelectionType: URL.self) { urls in
            SourceContextMenu(urls: urls, quickLookURL: $quickLookURL)
        } primaryAction: { urls in
            if let url = editor.activateSourceItems(urls) { quickLookURL = url }
        }
        .onKeyPress(.space) {
            toggleQuickLook()
            return .handled
        }
        .paneFocus(.source)
        .accessibilityLabel(Text("Source folder contents", bundle: .module))
    }

    private func toggleQuickLook() {
        if quickLookURL != nil {
            quickLookURL = nil
        } else {
            quickLookURL = editor.selectedSourceItems.first?.url
        }
    }
}

/// Context menu for selected source entries. Only read-only actions: the source is never changed.
struct SourceContextMenu: View {
    @Environment(EditorModel.self) private var editor
    let urls: Set<URL>
    @Binding var quickLookURL: URL?

    var body: some View {
        let items = editor.sourceContents.filter { urls.contains($0.url) }
        if let item = items.first, items.count == 1, item.isDirectory, !item.isPackage {
            Button {
                editor.openSourceItem(item)
            } label: {
                Text("Open", bundle: .module)
            }
            Button {
                editor.openSourceTab(showing: item.url)
            } label: {
                Text("Open in New Tab", bundle: .module)
            }
        }
        if let first = items.first {
            Button {
                quickLookURL = first.url
            } label: {
                Text("Quick Look", bundle: .module)
            }
        }
    }
}

#Preview(traits: .sourceBrowser) {
    @Previewable @State var quickLookURL: URL?
    @Previewable @Environment(EditorModel.self) var editor
    @Previewable @Environment(\.services) var services
    SourceListView(marks: SourceMarks(), filterMatches: [], quickLookURL: $quickLookURL)
        .task { await editor.loadSourceContents(using: services.fileSystem) }
        .frame(width: 480, height: 300)
}
