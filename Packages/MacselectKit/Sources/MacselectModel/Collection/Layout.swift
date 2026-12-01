/// How items dropped onto the image root are placed (concept §4.5).
public struct Layout: Hashable, Sendable, Codable {
    public enum RootDrop: String, Hashable, Sendable, Codable {
        /// Items land directly at the root of the image.
        case flat
        /// Items recreate their original path below the root.
        case originalPath
    }

    public var rootDrop: RootDrop

    public init(rootDrop: RootDrop = .flat) {
        self.rootDrop = rootDrop
    }
}
