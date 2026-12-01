import MacselectModel
import SwiftUI

/// Image type of a collection (concept §12.2): a new DMG per run or one continuous encrypted archive,
/// optionally with a complete image every n weeks.
struct ImageTypeSection: View {
    let action: Action
    let editing: CollectionOptionsEditor

    var body: some View {
        Section {
            Picker(selection: Binding(get: { action.mode }, set: editing.setMode)) {
                Text("A new image each time", bundle: .module).tag(Action.Mode.newImageEachRun)
                Text("One continuous archive", bundle: .module).tag(Action.Mode.continuousSparsebundle)
            } label: {
                Text("Image type", bundle: .module)
            }
            .pickerStyle(.radioGroup)

            if action.mode == .continuousSparsebundle {
                Toggle(isOn: fullImageEnabled) {
                    Text("Also write a complete image", bundle: .module)
                }
                if let weeks = action.fullImageEveryWeeks, CollectionOptions.writesFullImage(action) {
                    Stepper(
                        value: Binding(get: { weeks }, set: { editing.setFullImageEveryWeeks($0) }),
                        in: CollectionOptions.fullImageWeeksRange
                    ) {
                        Text("Every \(weeks) weeks", bundle: .module)
                            .monospacedDigit()
                    }
                    .accessibilityLabel(Text("Complete image interval in weeks", bundle: .module))
                    .accessibilityValue(Text("Every \(weeks) weeks", bundle: .module))
                }
            }
        } header: {
            Text("Image", bundle: .module)
        } footer: {
            Text(OptionsText.modeFooter(action.mode))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var fullImageEnabled: Binding<Bool> {
        Binding(
            get: { CollectionOptions.writesFullImage(action) },
            set: { enabled in
                editing.setFullImageEveryWeeks(
                    CollectionOptions.fullImageWeeks(enabled: enabled, current: action.fullImageEveryWeeks))
            })
    }
}

#Preview {
    let model = AppModel.preview
    let editing = CollectionOptionsEditor(
        collectionID: model.collections[0].id, appModel: model, editor: nil, undoManager: nil)
    return Form {
        ImageTypeSection(action: Action(), editing: editing)
        ImageTypeSection(action: Action(mode: .continuousSparsebundle, fullImageEveryWeeks: 4), editing: editing)
    }
    .formStyle(.grouped)
    .frame(width: 480)
}
