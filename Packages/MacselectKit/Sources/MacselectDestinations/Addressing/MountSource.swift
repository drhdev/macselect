import Foundation
import MacselectModel

/// One entry of the mount table (`getfsstat(2)`).
struct MountEntry: Hashable, Sendable {
    var mountPoint: URL
    /// `f_mntfromname`, e.g. `//user@nas.local/backup` or `nas.local:/volume1/backup`.
    var source: String
    /// `f_fstypename`, e.g. `smbfs` or `nfs`.
    var fileSystemType: String
}

/// Where a mounted network volume comes from, parsed from the mount table.
struct MountSource: Hashable, Sendable {
    var networkProtocol: Destination.NetworkProtocol
    /// Host key as built by `ShareAddress.hostKey`.
    var hostKey: String
    var components: [String]

    /// Parses `smbfs` sources (`//[domain;][user@]host/share`) and `nfs` sources (`host:/path`);
    /// `nil` for everything else.
    init?(entry: MountEntry) {
        switch entry.fileSystemType.lowercased() {
        case "smbfs":
            guard entry.source.hasPrefix("//") else { return nil }
            let rest = entry.source.dropFirst(2)
            guard let slash = rest.firstIndex(of: "/") else { return nil }
            var authority = String(rest[..<slash])
            if let at = authority.lastIndex(of: "@") {
                authority = String(authority[authority.index(after: at)...])
            }
            if let colon = authority.lastIndex(of: ":"), !authority.hasPrefix("[") {
                authority = String(authority[..<colon])
            }
            let host = authority.removingPercentEncoding ?? authority
            networkProtocol = .smb
            hostKey = ShareAddress.hostKey(host)
            components = Self.components(of: String(rest[rest.index(after: slash)...]))
        case "nfs":
            guard let colon = entry.source.firstIndex(of: ":") else { return nil }
            networkProtocol = .nfs
            hostKey = ShareAddress.hostKey(String(entry.source[..<colon]))
            components = Self.components(of: String(entry.source[entry.source.index(after: colon)...]))
        default:
            return nil
        }
        guard !hostKey.isEmpty else { return nil }
    }

    private static func components(of path: String) -> [String] {
        path.split(separator: "/").map { String($0).removingPercentEncoding ?? String($0) }
    }
}
