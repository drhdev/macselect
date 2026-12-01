import Foundation

/// Converts between absolute paths and the portable `~` form stored in collection files (concept §7.4).
public enum HomeDirectoryPath {
    /// Replaces a leading home directory with `~`.
    public static func abbreviate(_ path: String, home: String) -> String {
        let normalizedHome = home.hasSuffix("/") ? String(home.dropLast()) : home
        if path == normalizedHome { return "~" }
        if path.hasPrefix(normalizedHome + "/") {
            return "~" + path.dropFirst(normalizedHome.count)
        }
        return path
    }

    /// Replaces a leading `~` with the home directory.
    public static func expand(_ path: String, home: String) -> String {
        let normalizedHome = home.hasSuffix("/") ? String(home.dropLast()) : home
        if path == "~" { return normalizedHome }
        if path.hasPrefix("~/") {
            return normalizedHome + path.dropFirst()
        }
        return path
    }
}
