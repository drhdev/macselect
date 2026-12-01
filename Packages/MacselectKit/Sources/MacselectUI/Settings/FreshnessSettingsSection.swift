import MacselectModel
import SwiftUI

/// Settings → General: the freshness warning for rules without a maximum age of their own (concept §4.4).
struct FreshnessSettingsSection: View {
    let model: SettingsModel

    var body: some View {
        Section {
            Toggle(isOn: isEnabled) {
                Text("Warn about outdated files", bundle: .module)
                Text(
                    "Shows a warning when the newest file of a rule is older than this. Rules with their own maximum age keep it.",
                    bundle: .module)
            }
            if model.settings.defaultMaxAgeDays != nil {
                LabeledContent {
                    HStack(spacing: Spacing.small) {
                        TextField(value: days, format: .number) {
                            Text("Maximum age in days", bundle: .module)
                        }
                        .labelsHidden()
                        .multilineTextAlignment(.trailing)
                        .frame(width: 64)
                        Stepper(value: days, in: SettingsModel.freshnessDays) {
                            Text("Maximum age in days", bundle: .module)
                        }
                        .labelsHidden()
                    }
                } label: {
                    Text("Maximum age in days", bundle: .module)
                }
            }
        } header: {
            Text("Freshness Warning", bundle: .module)
        }
    }

    private var isEnabled: Binding<Bool> {
        Binding(
            get: { model.settings.defaultMaxAgeDays != nil },
            set: { enabled in
                Task { await model.setDefaultMaxAgeDays(enabled ? SettingsModel.defaultFreshnessDays : nil) }
            })
    }

    private var days: Binding<Int> {
        Binding(
            get: { model.settings.defaultMaxAgeDays ?? SettingsModel.defaultFreshnessDays },
            set: { value in Task { await model.setDefaultMaxAgeDays(value) } })
    }
}

#Preview {
    let model = SettingsModel(appModel: .preview)
    model.appModel.settings.defaultMaxAgeDays = 45
    return Form {
        FreshnessSettingsSection(model: model)
    }
    .formStyle(.grouped)
    .frame(width: 520)
}
