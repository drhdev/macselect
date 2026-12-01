import SwiftUI

/// Favorites and recently used folders of the source (concept §6.0). Choosing one opens it.
struct SourceLocationsView: View {
    @Environment(EditorModel.self) private var editor
    @Environment(\.services) private var services

    var body: some View {
        let home = services.paths.userHome
        let favorites = SourceFavorite.defaults(home: home)
        let recents = editor.recentSourceLocations(excluding: favorites.map(\.url))
        let selection = Binding<String?>(
            get: {
                let key = SourcePath.key(editor.sourceLocation)
                return (favorites.map(\.id) + recents.map(SourcePath.key)).first { $0 == key }
            },
            set: { key in
                guard let key else { return }
                editor.navigateSource(to: SourcePath.folder(path: key))
            })
        List(selection: selection) {
            Section {
                ForEach(favorites) { favorite in
                    Label {
                        Text(favorite.title)
                    } icon: {
                        Image(systemName: favorite.symbolName)
                    }
                    .help(SourcePath.display(favorite.url, home: home))
                    .tag(favorite.id)
                }
            } header: {
                Text("Favorites", bundle: .module)
            }
            if !recents.isEmpty {
                Section {
                    ForEach(recents, id: \.self) { url in
                        Label {
                            Text(SourcePath.name(of: url, home: home))
                        } icon: {
                            Image(systemName: "clock")
                        }
                        .help(SourcePath.display(url, home: home))
                        .tag(SourcePath.key(url))
                    }
                } header: {
                    Text("Recent", bundle: .module)
                }
            }
        }
        .listStyle(.sidebar)
        .accessibilityLabel(Text("Locations", bundle: .module))
    }
}

#Preview(traits: .sourceBrowser) {
    SourceLocationsView()
        .frame(width: 180, height: 360)
}
