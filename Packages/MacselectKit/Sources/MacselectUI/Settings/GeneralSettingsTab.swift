import MacselectModel
import MacselectPorts
import SwiftUI

/// Login item, notifications, the default freshness warning and including macselect's configuration.
struct GeneralSettingsTab: View {
    @Bindable var model: SettingsModel
    @Environment(\.openURL) private var openURL

    var body: some View {
        Form {
            Section {
                Toggle(isOn: openAtLoginBinding) {
                    Text("Open macselect at login", bundle: .module)
                    Text("Keeps schedules and drive triggers working after a restart.", bundle: .module)
                }
                .disabled(model.loginItemStatus == nil || model.isWorking)
                if model.loginItemStatus == .requiresApproval {
                    approvalHint
                }
            }
            Section {
                Toggle(isOn: notificationBinding(\.onSuccess)) {
                    Text("Backup succeeded", bundle: .module)
                }
                Toggle(isOn: notificationBinding(\.onWarning)) {
                    Text("Backup finished with warnings", bundle: .module)
                }
                Toggle(isOn: notificationBinding(\.onError)) {
                    Text("Backup failed", bundle: .module)
                }
                if model.notificationsDenied {
                    HStack {
                        StatusBadge(
                            .warning,
                            text: LocalizedStringResource(
                                "Notifications are turned off for macselect in System Settings.",
                                bundle: .macselectUI))
                        Spacer()
                        Button {
                            if let url = SystemSettingsPane.notifications.url { openURL(url) }
                        } label: {
                            Text("Open System Settings", bundle: .module)
                        }
                    }
                }
            } header: {
                Text("Notify Me When", bundle: .module)
            }
            FreshnessSettingsSection(model: model)
            ConfigurationInclusionSection(model: model)
        }
        .formStyle(.grouped)
    }

    private var approvalHint: some View {
        HStack {
            StatusBadge(
                .warning,
                text: LocalizedStringResource(
                    "Waiting for your approval in System Settings → General → Login Items.", bundle: .macselectUI))
            Spacer()
            Button {
                if let url = SystemSettingsPane.loginItems.url { openURL(url) }
            } label: {
                Text("Open System Settings", bundle: .module)
            }
        }
    }

    private var openAtLoginBinding: Binding<Bool> {
        Binding(
            get: { model.loginItemStatus == .enabled || model.loginItemStatus == .requiresApproval },
            set: { enabled in Task { await model.setOpenAtLogin(enabled) } })
    }

    private func notificationBinding(_ keyPath: WritableKeyPath<AppSettings.Notifications, Bool>) -> Binding<Bool> {
        Binding(
            get: { model.settings.notifications[keyPath: keyPath] },
            set: { enabled in Task { await model.setNotification(keyPath, enabled: enabled) } })
    }
}

#Preview {
    GeneralSettingsTab(model: SettingsModel(appModel: .preview))
        .frame(width: 520, height: 600)
        .environment(\.services, .preview)
}
