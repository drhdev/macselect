/// State of a resolved entry or tree node in the preview (concept §4.4). The UI always shows it
/// with symbol and text, never by color alone.
public enum EntryStatus: Hashable, Sendable, Codable {
    case ok
    case missing
    /// A rule found no matching file.
    case noMatches
    case noAccess
    case needsFullDiskAccess
    /// Readable only by root; copied through the privileged helper.
    case needsRoot
    /// Protected by SIP; not even root can read it.
    case systemProtected
    /// The newest match is older than the configured maximum age.
    case stale(days: Int)

    /// Whether the entry still ends up in the image.
    public var isIncluded: Bool {
        switch self {
        case .ok, .needsRoot, .stale: true
        case .missing, .noMatches, .noAccess, .needsFullDiskAccess, .systemProtected: false
        }
    }

    /// Whether the status should be reported as a warning.
    public var isWarning: Bool { self != .ok && self != .needsRoot }
}
