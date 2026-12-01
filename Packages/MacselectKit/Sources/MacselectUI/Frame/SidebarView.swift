import MacselectModel
import SwiftUI

/// Placeholder sidebar with the collection list; replaced by work package B6.
struct SidebarView: View {
    @Environment(AppModel.self) private var appModel

    var body: some View {
        @Bindable var appModel = appModel
        List(selection: $appModel.selectedCollectionID) {
            Section {
                ForEach(appModel.collections) { collection in
                    Label {
                        Text(collection.name)
                    } icon: {
                        CollectionIcon(collection)
                    }
                    .tag(collection.id)
                }
            } header: {
                Text("Collections", bundle: .module)
            }
        }
    }
}

#Preview {
    SidebarView()
        .environment(AppModel.preview)
}
