import SwiftUI

/// Source and target pane, side by side or stacked depending on the editor's orientation.
struct EditorSplitView: View {
    @Environment(EditorModel.self) private var editor

    var body: some View {
        switch editor.splitOrientation {
        case .sideBySide:
            HSplitView { panes }
        case .stacked:
            VSplitView { panes }
        }
    }

    @ViewBuilder private var panes: some View {
        SourceBrowserView()
            .frame(minWidth: Spacing.paneMinimumWidth, minHeight: 200)
        TargetTreeView()
            .frame(minWidth: Spacing.paneMinimumWidth, minHeight: 200)
    }
}

#Preview {
    EditorSplitView()
        .environment(EditorModel(sourceLocation: ServiceContainer.preview.paths.userHome))
}
