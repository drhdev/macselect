import MacselectPorts
import SwiftUI

/// Root helper status (concept §12.5) and Full Disk Access.
struct PrivilegesSettingsTab: View {
    @Bindable var model: SettingsModel
    @Environment(\.openURL) private var openURL

    var body: some View {
        Form {
            Section {
                HStack {
                    helperBadge
                    Spacer()
                    helperButton
                }
                Text(
                    "The helper copies only files you approved with your administrator password, for example from /etc. It is optional.",
                    bundle: .module
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            } header: {
                Text("Helper for Protected Files", bundle: .module)
            }
            Section {
                switch model.hasFullDiskAccess {
                case .some(true):
                    StatusBadge(
                        .ok, text: LocalizedStringResource("macselect has Full Disk Access.", bundle: .macselectUI))
                case .some(false):
                    FullDiskAccessHint(showsCheckAgain: true) {
                        Task { await model.refreshFullDiskAccess() }
                    }
                case .none:
                    ProgressView()
                        .controlSize(.small)
                }
            } header: {
                Text("Full Disk Access", bundle: .module)
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder private var helperBadge: some View {
        switch model.helperStatus {
        case .installed(let version):
            StatusBadge(.ok, text: LocalizedStringResource("Installed, version \(version)", bundle: .macselectUI))
        case .outdated(let version):
            StatusBadge(
                .warning, text: LocalizedStringResource("Outdated, version \(version)", bundle: .macselectUI))
        case .requiresApproval:
            StatusBadge(
                .warning,
                text: LocalizedStringResource(
                    "Waiting for your approval in System Settings → General → Login Items.", bundle: .macselectUI))
        case .notInstalled:
            StatusBadge(.info, text: LocalizedStringResource("Not installed", bundle: .macselectUI))
        case nil:
            ProgressView()
                .controlSize(.small)
        }
    }

    @ViewBuilder private var helperButton: some View {
        switch model.helperStatus {
        case .notInstalled, .outdated:
            Button {
                Task { await model.installHelper() }
            } label: {
                Text("Install Helper…", bundle: .module)
            }
            .disabled(model.isWorking)
        case .requiresApproval:
            Button {
                if let url = SystemSettingsPane.loginItems.url { openURL(url) }
            } label: {
                Text("Open System Settings", bundle: .module)
            }
        case .installed:
            Button(role: .destructive) {
                Task { await model.removeHelper() }
            } label: {
                Text("Remove Helper", bundle: .module)
            }
            .disabled(model.isWorking)
        case nil:
            EmptyView()
        }
    }
}

#Preview {
    PrivilegesSettingsTab(model: SettingsModel(appModel: .preview))
        .frame(width: 520, height: 360)
        .environment(\.services, .preview)
}
