import MacselectModel
import MacselectPorts
import SwiftUI

/// Inline form for a network share on a discovered or typed-in server (concept §12.4). SMB asks for user
/// name and password (stored in the keychain), NFS shows the Synology notes instead.
struct NetworkShareForm: View {
    let initialHost: String
    let onAdd: (Destination, SecretData?) -> Void
    let onCancel: () -> Void

    @State private var host = ""
    @State private var networkProtocol: Destination.NetworkProtocol = .smb
    @State private var sharePath = ""
    @State private var username = ""
    @State private var password = ""
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case host, share
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            TextField(text: $host, prompt: Text(verbatim: "nas.local")) {
                Text("Server", bundle: .module)
            }
            .editsText()
            .focused($focusedField, equals: .host)
            Picker(selection: $networkProtocol) {
                Text(verbatim: "SMB").tag(Destination.NetworkProtocol.smb)
                Text(verbatim: "NFS").tag(Destination.NetworkProtocol.nfs)
            } label: {
                Text("Connection", bundle: .module)
            }
            .pickerStyle(.segmented)
            TextField(text: $sharePath, prompt: Text(verbatim: "backup")) {
                Text("Shared folder", bundle: .module)
            }
            .editsText()
            .focused($focusedField, equals: .share)
            switch networkProtocol {
            case .smb:
                TextField(text: $username) {
                    Text("User name", bundle: .module)
                }
                .editsText()
                SecureField(text: $password) {
                    Text("Password", bundle: .module)
                }
                .editsText()
                Text("The password is kept in your keychain.", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            case .nfs:
                Text(
                    "On a Synology, allow connections from non-privileged ports in the NFS rule of the shared folder and map users so macselect may write.",
                    bundle: .module
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button(role: .cancel, action: cancel) {
                    Text("Cancel", bundle: .module)
                }
                Button(action: add) {
                    Text("Add", bundle: .module)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(shareURL == nil)
            }
        }
        .onAppear {
            host = initialHost
            focusedField = initialHost.isEmpty ? .host : .share
        }
        .onDisappear { password = "" }
    }

    private var shareURL: URL? {
        CollectionEditing.networkShareURL(protocol: networkProtocol, host: host, path: sharePath)
    }

    private func add() {
        guard let shareURL else { return }
        let destination = CollectionEditing.networkDestination(url: shareURL, username: username)
        let secret: SecretData? =
            networkProtocol == .smb && !password.isEmpty && !username.isEmpty ? SecretData(password) : nil
        password = ""
        onAdd(destination, secret)
    }

    private func cancel() {
        password = ""
        onCancel()
    }
}

#Preview {
    NetworkShareForm(initialHost: "diskstation.local", onAdd: { _, _ in }, onCancel: {})
        .padding()
        .frame(width: 360)
}
