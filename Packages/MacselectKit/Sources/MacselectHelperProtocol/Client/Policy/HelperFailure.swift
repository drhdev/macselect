import Foundation

/// An error of the helper as it travels over XPC: an `NSError` in `HelperConstants.errorDomain`.
///
/// The helper deliberately works with this small type instead of `MacselectError`: it never formats
/// localized texts (no resource bundle lookup in the LaunchDaemon, E16). The app turns it into a
/// `MacselectError` with a plain-language message.
public struct HelperFailure: Error, Hashable, Sendable {
    /// Key of the affected path in `NSError.userInfo`.
    public static let pathKey = "path"

    public var code: HelperErrorCode
    /// The path the failure is about, empty when there is none.
    public var path: String
    /// Technical detail for logs; never contains file contents.
    public var detail: String

    /// Creates a failure.
    public init(_ code: HelperErrorCode, path: String = "", detail: String = "") {
        self.code = code
        self.path = path
        self.detail = detail
    }

    /// The failure as `NSError` for the XPC reply.
    public var nsError: NSError {
        NSError(
            domain: HelperConstants.errorDomain, code: code.rawValue,
            userInfo: [Self.pathKey: path, NSLocalizedFailureReasonErrorKey: detail])
    }

    /// Reads a failure back from an XPC error; `nil` for errors of other domains (e.g. connection errors).
    /// - Parameter error: the error the remote call threw.
    public init?(_ error: any Error) {
        let nsError = error as NSError
        guard nsError.domain == HelperConstants.errorDomain, let code = HelperErrorCode(rawValue: nsError.code) else {
            return nil
        }
        self.init(
            code, path: nsError.userInfo[Self.pathKey] as? String ?? "",
            detail: nsError.userInfo[NSLocalizedFailureReasonErrorKey] as? String ?? "")
    }
}
