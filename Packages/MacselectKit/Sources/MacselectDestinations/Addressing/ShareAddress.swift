import Foundation
import MacselectModel

/// The parts of a network share URL that matter for mounting (concept §7.5, §12.4).
///
/// The protocol comes from the URL scheme (E5). For SMB the first path component is the share and the rest is a
/// subfolder inside it. For NFS the whole path is the export, because an NFS export can be mounted at any
/// depth. User names and passwords embedded in the URL are never used for the mount URL.
struct ShareAddress: Hashable, Sendable {
    let networkProtocol: Destination.NetworkProtocol
    /// Host in lowercase, without a trailing dot.
    let host: String
    let port: Int?
    /// Components that are mounted.
    let shareComponents: [String]
    /// Components below the mounted share that hold the images.
    let subfolderComponents: [String]
    /// User name given in the URL itself, if any.
    let userInURL: String?

    /// Default ports, used to probe reachability.
    static let smbPort = 445
    static let nfsPort = 2049

    /// Parses a share URL. Throws `networkMountFailed` for unknown schemes, a missing host or a missing share.
    init(url: URL) throws(MacselectError) {
        guard let scheme = url.scheme?.lowercased(), let kind = Destination.NetworkProtocol(rawValue: scheme) else {
            throw .networkMountFailed(
                url: Self.redacted(url), detail: "Only smb:// and nfs:// addresses are supported.")
        }
        guard let rawHost = url.host(percentEncoded: false), !rawHost.isEmpty else {
            throw .networkMountFailed(url: Self.redacted(url), detail: "The address names no server.")
        }
        let components = url.pathComponents.filter { $0 != "/" && !$0.isEmpty && $0 != "." }
        if components.contains("..") {
            throw .networkMountFailed(url: Self.redacted(url), detail: "The address must not contain “..”.")
        }
        guard !components.isEmpty else {
            throw .networkMountFailed(url: Self.redacted(url), detail: "The address names no shared folder.")
        }
        networkProtocol = kind
        host = Self.normalizedHost(rawHost)
        port = url.port
        switch kind {
        case .smb:
            shareComponents = [components[0]]
            subfolderComponents = Array(components.dropFirst())
        case .nfs:
            shareComponents = components
            subfolderComponents = []
        }
        userInURL = url.user(percentEncoded: false).flatMap { $0.isEmpty ? nil : $0 }
    }

    /// The URL handed to NetFS: scheme, host, port and share, nothing else.
    var mountURL: URL {
        var components = URLComponents()
        components.scheme = networkProtocol.rawValue
        components.host = host
        components.port = port
        components.path = "/" + shareComponents.joined(separator: "/")
        return components.url ?? URL(filePath: "/")
    }

    /// Port used to probe whether the server answers.
    var probePort: Int {
        port ?? (networkProtocol == .smb ? Self.smbPort : Self.nfsPort)
    }

    /// Human-readable name such as `nas.local/backup/mac`.
    var displayName: String {
        ([host] + shareComponents + subfolderComponents).joined(separator: "/")
    }

    /// All path components from the share root to the image folder.
    var fullComponents: [String] { shareComponents + subfolderComponents }

    /// When `mounted` is this share or a parent of it, the components to append to its mount point;
    /// `nil` when it is a different share.
    func remainder(below mounted: MountSource) -> [String]? {
        guard mounted.networkProtocol == networkProtocol, mounted.hostKey == Self.hostKey(host) else { return nil }
        let ours = fullComponents
        guard !mounted.components.isEmpty, mounted.components.count <= ours.count else { return nil }
        for (index, component) in mounted.components.enumerated() {
            let same =
                networkProtocol == .smb
                ? component.compare(ours[index], options: [.caseInsensitive]) == .orderedSame
                : component == ours[index]
            guard same else { return nil }
        }
        return Array(ours.dropFirst(mounted.components.count))
    }

    // MARK: - Helpers

    static func normalizedHost(_ host: String) -> String {
        var result = host.lowercased()
        while result.hasSuffix(".") { result.removeLast() }
        return result
    }

    /// A key that treats `nas`, `nas.local` and the Bonjour form `nas._smb._tcp.local` as the same host.
    static func hostKey(_ host: String) -> String {
        var key = normalizedHost(host).replacing(" ", with: "-")
        for suffix in ["._smb._tcp.local", "._nfs._tcp.local", ".local"] where key.hasSuffix(suffix) {
            key.removeLast(suffix.count)
            break
        }
        return key
    }

    /// The URL as text without user name or password, safe for messages and logs.
    static func redacted(_ url: URL) -> String {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return "" }
        components.user = nil
        components.password = nil
        components.query = nil
        components.fragment = nil
        return components.string ?? ""
    }
}
