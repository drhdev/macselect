import MacselectModel
import MacselectPorts
import SwiftUI

/// Destination picker in everyday language (concept §6.1 point 6): connected drives, NAS devices found on
/// the network and "Choose Folder…". No URL syntax unless the user types a server by hand.
struct AddDestinationSection: View {
    let discovery: DestinationDiscovery
    let existing: [Destination]
    let onAdd: (Destination, SecretData?) -> Void
    let onChooseFolder: () -> Void

    /// Host of the server whose share form is open; empty string for a server typed by hand.
    @State private var formHost: String?

    var body: some View {
        Section {
            ForEach(discovery.drives) { drive in
                if let destination = CollectionEditing.destination(forDrive: drive) {
                    addButton(
                        title: Text(drive.name), detail: Text("Connected drive", bundle: .module),
                        symbol: "externaldrive", isAdded: CollectionEditing.contains(existing, sameAs: destination)
                    ) {
                        onAdd(destination, nil)
                    }
                }
            }
            ForEach(discovery.servers) { server in
                addButton(
                    title: Text(server.name), detail: Text("Found on the network", bundle: .module),
                    symbol: "server.rack", isAdded: false
                ) {
                    formHost = server.host
                }
            }
            if let formHost {
                NetworkShareForm(
                    initialHost: formHost,
                    onAdd: { destination, secret in
                        onAdd(destination, secret)
                        self.formHost = nil
                    },
                    onCancel: { self.formHost = nil }
                )
                .id(formHost)
            }
            HStack {
                Button(action: onChooseFolder) {
                    Label {
                        Text("Choose Folder…", bundle: .module)
                    } icon: {
                        Image(systemName: "folder.badge.plus")
                    }
                }
                Button {
                    formHost = ""
                } label: {
                    Label {
                        Text("Other Server…", bundle: .module)
                    } icon: {
                        Image(systemName: "network")
                    }
                }
            }
        } header: {
            Text("Add a Destination", bundle: .module)
        } footer: {
            if discovery.drives.isEmpty && discovery.servers.isEmpty {
                Text("Connect a drive or join your home network to see more destinations here.", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func addButton(
        title: Text, detail: Text, symbol: String, isAdded: Bool, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack {
                Label {
                    VStack(alignment: .leading) {
                        title
                        detail
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: symbol)
                }
                Spacer()
                Image(systemName: isAdded ? "checkmark" : "plus.circle")
                    .foregroundStyle(isAdded ? Color.secondary : Color.accentColor)
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(isAdded)
        .accessibilityValue(isAdded ? Text("Already added", bundle: .module) : Text(verbatim: ""))
    }
}

#Preview {
    let discovery = DestinationDiscovery()
    discovery.setServers([DiscoveredServer(name: "DiskStation", host: "diskstation.local", offersSMB: true)])
    discovery.setDrives([
        VolumeInfo(
            name: "KEY-01", uuid: "1234", mountPoint: URL(filePath: "/Volumes/KEY-01"), fileSystem: .exfat,
            availableBytes: 10_000_000_000, totalBytes: 32_000_000_000, isInternal: false, isRemovable: true,
            isNetwork: false)
    ])
    return Form {
        AddDestinationSection(discovery: discovery, existing: [], onAdd: { _, _ in }, onChooseFolder: {})
    }
    .formStyle(.grouped)
    .frame(width: 380)
}
