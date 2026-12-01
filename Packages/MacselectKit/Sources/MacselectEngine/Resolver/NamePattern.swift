import Darwin
import MacselectModel

/// A compiled set of name patterns of a rule (glob or regular expression), matched against file names.
///
/// Matching ignores case, like the default APFS volumes. Glob patterns match hidden files (leading `.`)
/// only when the pattern itself starts with a dot, as in the shell.
struct NamePattern {
    private enum Matcher {
        case glob(String)
        case regex(Regex<AnyRegexOutput>)
    }

    private let matchers: [Matcher]

    /// - Throws: `invalidRule` when a regular expression does not compile.
    init(patterns: [String], syntax: Rule.PatternSyntax, label: String) throws(MacselectError) {
        let effective = patterns.filter { !$0.isEmpty }
        switch syntax {
        case .glob:
            matchers = (effective.isEmpty ? ["*"] : effective).map { .glob($0) }
        case .regex:
            var compiled: [Matcher] = []
            for pattern in effective.isEmpty ? [".*"] : effective {
                do {
                    compiled.append(.regex(try Regex(pattern).ignoresCase()))
                } catch {
                    throw .invalidRule(reason: "\(label) – “\(pattern)”")
                }
            }
            matchers = compiled
        }
    }

    /// Whether `name` matches at least one pattern.
    func matches(_ name: String) -> Bool {
        matchers.contains { matcher in
            switch matcher {
            case .glob(let pattern):
                Self.glob(pattern, matches: name, flags: FNM_CASEFOLD | FNM_PERIOD)
            case .regex(let regex):
                (try? regex.firstMatch(in: name)) != nil
            }
        }
    }

    /// Whether `name` matches one of the exclude patterns. Exclude patterns also match hidden names.
    static func isExcluded(_ name: String, by patterns: [ExcludePattern]) -> Bool {
        patterns.contains { glob($0.pattern, matches: name, flags: FNM_CASEFOLD) }
    }

    private static func glob(_ pattern: String, matches name: String, flags: Int32) -> Bool {
        fnmatch(pattern, name, flags) == 0
    }
}
