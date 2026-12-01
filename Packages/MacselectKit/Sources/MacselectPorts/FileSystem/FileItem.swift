import Foundation
import MacselectModel

/// Whether and how the current user can read an item.
public enum FileAccess: Hashable, Sendable {
    case readable
    case noAccess
    case needsFullDiskAccess
    /// Owned by root and not readable by the user; the privileged helper can copy it.
    case needsRoot
    /// Protected by SIP.
    case systemProtected

    /// The matching preview status.
    public var entryStatus: EntryStatus {
        switch self {
        case .readable: .ok
        case .noAccess: .noAccess
        case .needsFullDiskAccess: .needsFullDiskAccess
        case .needsRoot: .needsRoot
        case .systemProtected: .systemProtected
        }
    }
}

/// Metadata of a file or folder, read in one go with prefetched resource keys (CLAUDE.md 3a).
public struct FileItem: Hashable, Sendable, Identifiable {
    public var id: URL { url }
    public var url: URL
    public var name: String
    public var isDirectory: Bool
    /// Bundles such as `.app` or `.photoslibrary`, shown as files in the browser.
    public var isPackage: Bool
    public var isHidden: Bool
    public var isSymbolicLink: Bool
    public var size: Int64
    public var creationDate: Date?
    public var modificationDate: Date?
    public var access: FileAccess

    public init(
        url: URL,
        name: String,
        isDirectory: Bool,
        isPackage: Bool = false,
        isHidden: Bool = false,
        isSymbolicLink: Bool = false,
        size: Int64,
        creationDate: Date? = nil,
        modificationDate: Date? = nil,
        access: FileAccess = .readable
    ) {
        self.url = url
        self.name = name
        self.isDirectory = isDirectory
        self.isPackage = isPackage
        self.isHidden = isHidden
        self.isSymbolicLink = isSymbolicLink
        self.size = size
        self.creationDate = creationDate
        self.modificationDate = modificationDate
        self.access = access
    }
}
