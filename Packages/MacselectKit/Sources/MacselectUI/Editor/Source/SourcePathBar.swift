import SwiftUI

/// Path bar of the source: one button per folder from the root to the visible folder.
struct SourcePathBar: View {
    @Environment(EditorModel.self) private var editor
    @Environment(\.services) private var services

    var body: some View {
        let home = services.paths.userHome
        let components = editor.sourcePathComponents
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 2) {
                    ForEach(components, id: \.self) { url in
                        if url != components.first {
                            Image(systemName: "chevron.compact.right")
                                .foregroundStyle(.tertiary)
                                .accessibilityHidden(true)
                        }
                        Button(SourcePath.name(of: url, home: home)) {
                            editor.navigateSource(to: url)
                        }
                        .buttonStyle(.borderless)
                        .fontWeight(url == components.last ? .semibold : .regular)
                        .lineLimit(1)
                        .help(SourcePath.display(url, home: home))
                        .accessibilityHint(Text("Opens this folder", bundle: .module))
                        .id(url)
                    }
                }
                .font(.callout)
            }
            .scrollIndicators(.never)
            .onChange(of: editor.sourceLocation, initial: true) {
                proxy.scrollTo(components.last, anchor: .trailing)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Path", bundle: .module))
    }
}

#Preview(traits: .sourceBrowser) {
    SourcePathBar()
        .frame(width: 300)
        .padding()
}
