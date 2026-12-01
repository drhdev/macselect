import Foundation

/// The prefix that scopes every keychain item macselect creates.
///
/// Release, development and test builds use different prefixes, so a dev build or a test never reads or
/// overwrites the items of an installed release (CLAUDE.md §7).
public struct KeychainServicePrefix: Hashable, Sendable, CustomStringConvertible {
    /// The prefix as written into the keychain, e.g. `local.macselect`.
    public let rawValue: String

    /// Creates a prefix. Returns `nil` for an empty string or one containing whitespace or control characters.
    public init?(rawValue: String) {
        let forbidden = CharacterSet.whitespacesAndNewlines.union(.controlCharacters)
        guard !rawValue.isEmpty, rawValue.unicodeScalars.allSatisfy({ !forbidden.contains($0) }) else {
            return nil
        }
        self.rawValue = rawValue
    }

    private init(validated rawValue: String) {
        self.rawValue = rawValue
    }

    /// Prefix of the installed release (`local.macselect`).
    public static let release = KeychainServicePrefix(validated: "local.macselect")

    /// Prefix of development builds (`local.macselect.dev`).
    public static let development = KeychainServicePrefix(validated: "local.macselect.dev")

    /// Prefix for stage-2 tests: `local.macselect.test.<UUID>`, unique per test run.
    public static func test(_ id: UUID = UUID()) -> KeychainServicePrefix {
        KeychainServicePrefix(validated: "local.macselect.test.\(id.uuidString)")
    }

    public var description: String { rawValue }
}
