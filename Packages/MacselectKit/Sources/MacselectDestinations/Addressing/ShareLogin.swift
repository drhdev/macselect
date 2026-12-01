import Foundation
import MacselectModel
import MacselectPorts

/// How to log in to a share. The password is only held as `SecretData` and never logged.
enum ShareLogin: Sendable, CustomStringConvertible {
    /// NFS has no user login; access is controlled by the server's IP rules (concept §12.4).
    case none
    /// SMB without a user name.
    case guest
    case user(name: String, password: SecretData)

    var description: String {
        switch self {
        case .none: "none"
        case .guest: "guest"
        case .user(let name, _): "user \(name)"
        }
    }

    /// Looks up the credentials of a share (E5, E18): user name from the destination (or the URL), password
    /// from the keychain under the share URL and user name. Throws `passwordMissing` when a user name is set
    /// but no password is stored.
    static func resolve(
        for address: ShareAddress, url: URL, username: String?, secrets: any SecretStoring
    ) async throws(MacselectError) -> ShareLogin {
        guard address.networkProtocol == .smb else { return .none }
        let trimmed = username?.trimmingCharacters(in: .whitespaces)
        guard let name = (trimmed?.isEmpty == false ? trimmed : nil) ?? address.userInURL else { return .guest }
        guard let password = try await secrets.secret(for: .networkCredential(url: url, username: name)),
            !password.isEmpty
        else { throw .passwordMissing }
        return .user(name: name, password: password)
    }
}
