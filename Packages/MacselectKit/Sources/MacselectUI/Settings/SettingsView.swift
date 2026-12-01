import SwiftUI

/// The Settings scene (⌘,): General (login item, notifications, freshness, configuration), Password and Privileges.
struct SettingsView: View {
    @Environment(AppModel.self) private var appModel
    @State private var model: SettingsModel?

    var body: some View {
        Group {
            if let model {
                SettingsTabs(model: model)
            } else {
                ProgressView()
            }
        }
        .frame(width: 520)
        .onAppear {
            if model == nil { model = SettingsModel(appModel: appModel) }
        }
    }
}

private struct SettingsTabs: View {
    @Bindable var model: SettingsModel
    @Environment(AppModel.self) private var appModel

    var body: some View {
        TabView {
            Tab {
                GeneralSettingsTab(model: model)
            } label: {
                Label {
                    Text("General", bundle: .module)
                } icon: {
                    Image(systemName: "gearshape")
                }
            }
            Tab {
                PasswordSettingsTab(model: model)
            } label: {
                Label {
                    Text("Password", bundle: .module)
                } icon: {
                    Image(systemName: "key")
                }
            }
            Tab {
                PrivilegesSettingsTab(model: model)
            } label: {
                Label {
                    Text("Privileges", bundle: .module)
                } icon: {
                    Image(systemName: "lock.shield")
                }
            }
        }
        .scenePadding()
        .task {
            if !appModel.isLoaded { await appModel.load() }
            await model.refresh()
        }
        .alert(isPresented: errorBinding, error: model.error) {
            Button {
                model.error = nil
            } label: {
                Text("OK", bundle: .module)
            }
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })
    }
}

#Preview {
    SettingsView()
        .environment(AppModel.preview)
        .environment(\.services, .preview)
}
