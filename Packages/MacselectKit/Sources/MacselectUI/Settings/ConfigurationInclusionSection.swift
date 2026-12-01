import MacselectModel
import SwiftUI

/// Settings → General: "Include macselect's Configuration…" adds the collections and settings to a collection
/// the user picks from the menu (concept §12.1). Undoable with ⌘Z while the settings window is in front.
struct ConfigurationInclusionSection: View {
    let model: SettingsModel
    @Environment(\.undoManager) private var undoManager

    var body: some View {
        Section {
            LabeledContent {
                Menu {
                    ForEach(model.inclusionTargets) { collection in
                        Button {
                            Task { await model.includeConfiguration(in: collection.id, undoManager: undoManager) }
                        } label: {
                            Text(verbatim: collection.name)
                        }
                    }
                } label: {
                    Text("Include macselect's Configuration…", bundle: .module)
                }
                .fixedSize()
                .disabled(model.inclusionTargets.isEmpty)
                .accessibilityHint(
                    Text("Choose the collection that backs up macselect's configuration.", bundle: .module))
            } label: {
                Text("Back up macselect itself", bundle: .module)
                Text(
                    "Adds your collections and settings to a collection. Passwords stay in the keychain and are never included.",
                    bundle: .module)
            }
            if let result = model.configurationInclusion {
                StatusBadge(result.level, text: result.message)
            }
        } header: {
            Text("macselect's Configuration", bundle: .module)
        }
    }
}

extension SettingsModel.ConfigurationInclusionResult {
    var level: StatusLevel {
        switch self {
        case .added: .ok
        case .alreadyIncluded: .info
        case .notFound: .warning
        }
    }

    var message: LocalizedStringResource {
        switch self {
        case .added(let count, let collectionName):
            LocalizedStringResource("Added \(count) items to “\(collectionName)”.", bundle: .macselectUI)
        case .alreadyIncluded(let collectionName):
            LocalizedStringResource("“\(collectionName)” already includes the configuration.", bundle: .macselectUI)
        case .notFound:
            LocalizedStringResource("macselect's configuration was not found on this Mac.", bundle: .macselectUI)
        }
    }
}

#Preview {
    let model = SettingsModel(appModel: .preview)
    model.configurationInclusion = .added(count: 2, collectionName: "Enpass")
    return Form {
        ConfigurationInclusionSection(model: model)
    }
    .formStyle(.grouped)
    .frame(width: 520)
}
