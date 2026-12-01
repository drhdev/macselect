import Darwin

/// Glob matching for fakes (`*`, `?`, `[…]`), case-sensitive like APFS defaults.
enum GlobMatcher {
    static func matches(_ name: String, pattern: String) -> Bool {
        fnmatch(pattern, name, 0) == 0
    }

    static func matchesAny(_ name: String, patterns: [String]) -> Bool {
        patterns.contains { matches(name, pattern: $0) }
    }
}
