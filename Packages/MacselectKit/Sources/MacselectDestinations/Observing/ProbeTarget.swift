import Foundation

/// Which host and port a reachability check probes. Accepts `nas.local`, `nas.local:445`, `[fe80::1]:445`
/// and share URLs (`smb://nas.local/backup`, `nfs://nas.local/volume1`); the port defaults to the protocol's
/// port, SMB when nothing else is known.
struct ProbeTarget: Hashable, Sendable {
    var host: String
    var port: Int

    init?(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.contains("://") {
            guard let url = URL(string: trimmed), let host = url.host(percentEncoded: false), !host.isEmpty
            else { return nil }
            let scheme = url.scheme?.lowercased()
            self.host = ShareAddress.normalizedHost(host)
            self.port = url.port ?? (scheme == "nfs" ? ShareAddress.nfsPort : ShareAddress.smbPort)
            return
        }
        if trimmed.hasPrefix("[") {
            guard let close = trimmed.firstIndex(of: "]") else { return nil }
            host = String(trimmed[trimmed.index(after: trimmed.startIndex)..<close])
            let rest = trimmed[trimmed.index(after: close)...]
            if rest.isEmpty {
                port = ShareAddress.smbPort
            } else {
                guard rest.hasPrefix(":"), let value = Int(rest.dropFirst()), (1...65_535).contains(value)
                else { return nil }
                port = value
            }
            return
        }
        let parts = trimmed.split(separator: ":", omittingEmptySubsequences: false)
        switch parts.count {
        case 1:
            host = ShareAddress.normalizedHost(trimmed)
            port = ShareAddress.smbPort
        case 2:
            guard !parts[0].isEmpty, let value = Int(parts[1]), (1...65_535).contains(value) else { return nil }
            host = ShareAddress.normalizedHost(String(parts[0]))
            port = value
        default:
            // A bare IPv6 address without brackets.
            host = trimmed
            port = ShareAddress.smbPort
        }
        guard !host.isEmpty else { return nil }
    }
}
