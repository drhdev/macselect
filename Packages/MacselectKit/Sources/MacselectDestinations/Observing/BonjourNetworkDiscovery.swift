import Foundation
import MacselectPorts
import Network

/// Finds NAS devices that announce SMB via Bonjour (`_smb._tcp`, concept §12.4).
///
/// Uses `NetworkBrowser`, the structured-concurrency form of `NWBrowser`, so no dispatch queue is needed.
/// Browsing runs only while the stream is consumed, i.e. while the destination picker is open.
public struct BonjourNetworkDiscovery: NetworkDiscovering {
    static let serviceType = "_smb._tcp"

    /// Creates a discovery for the local Bonjour domain.
    public init() {}

    /// The current list of servers, sorted by name, re-emitted on every change.
    public func servers() -> AsyncStream<[DiscoveredServer]> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let task = Task(priority: .userInitiated) {
                let browser = NetworkBrowser(for: .bonjour(Self.serviceType, domain: "local."))
                do {
                    try await browser.run { endpoints in
                        continuation.yield(DiscoveredServerList.servers(fromServiceNames: endpoints.map(\.name)))
                    }
                } catch {
                    if !Task.isCancelled {
                        destinationLogger.error("Bonjour browsing stopped: \(String(describing: error))")
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

/// Turns Bonjour service names into servers.
enum DiscoveredServerList {
    /// One server per host, sorted by name. The host is the service name as a `.local` name, which is how
    /// Synology and macOS announce themselves; the user can still edit it in the picker.
    static func servers(fromServiceNames names: [String]) -> [DiscoveredServer] {
        var byHost: [String: DiscoveredServer] = [:]
        for name in names {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let host = localHostName(forServiceName: trimmed) else { continue }
            if byHost[host] == nil {
                byHost[host] = DiscoveredServer(name: trimmed, host: host, offersSMB: true)
            }
        }
        return byHost.values.sorted {
            let order = $0.name.localizedStandardCompare($1.name)
            return order == .orderedSame ? $0.host < $1.host : order == .orderedAscending
        }
    }

    /// `My NAS` → `my-nas.local`. Characters outside letters, digits and `-` become `-`; `nil` when nothing
    /// usable is left.
    static func localHostName(forServiceName name: String) -> String? {
        var label = ""
        for character in name.lowercased() {
            if character.isASCII && (character.isLetter || character.isNumber) {
                label.append(character)
            } else if !label.hasSuffix("-") {
                label.append("-")
            }
        }
        while label.hasPrefix("-") { label.removeFirst() }
        while label.hasSuffix("-") { label.removeLast() }
        return label.isEmpty ? nil : label + ".local"
    }
}
