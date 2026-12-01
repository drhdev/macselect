import Darwin
import MacselectModel

/// Glob matching of item names against exclude patterns (`*`, `?`, `[…]`), case-sensitive.
enum ExcludeMatcher {
    /// Whether `name` matches at least one pattern.
    static func matchesAny(_ name: String, patterns: [ExcludePattern]) -> Bool {
        patterns.contains { fnmatch($0.pattern, name, 0) == 0 }
    }
}
