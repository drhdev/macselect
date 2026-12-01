import Foundation
import MacselectModel
import SwiftUI

/// Severity of a status, always shown with symbol, color and text, never with color alone.
public enum StatusLevel: Hashable, Sendable, CaseIterable {
    case ok
    case info
    case warning
    case error
    case running

    public var symbolName: String {
        switch self {
        case .ok: "checkmark.circle.fill"
        case .info: "info.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .error: "xmark.octagon.fill"
        case .running: "arrow.triangle.2.circlepath"
        }
    }

    public var tint: Color {
        switch self {
        case .ok: .green
        case .info: .secondary
        case .warning: .orange
        case .error: .red
        case .running: .accentColor
        }
    }

    /// Short default text for the level.
    public var label: LocalizedStringResource {
        switch self {
        case .ok: LocalizedStringResource("OK", bundle: .macselectUI)
        case .info: LocalizedStringResource("Note", bundle: .macselectUI)
        case .warning: LocalizedStringResource("Warning", bundle: .macselectUI)
        case .error: LocalizedStringResource("Error", bundle: .macselectUI)
        case .running: LocalizedStringResource("Running", bundle: .macselectUI)
        }
    }
}

// MARK: - Model mappings

extension EntryStatus {
    public var level: StatusLevel {
        switch self {
        case .ok: .ok
        case .needsRoot, .moved: .info
        case .stale, .noMatches: .warning
        case .missing, .noAccess, .needsFullDiskAccess, .systemProtected: .error
        }
    }

    /// Text shown next to an entry in the target tree.
    public var label: LocalizedStringResource {
        switch self {
        case .ok: LocalizedStringResource("OK", bundle: .macselectUI)
        case .missing: LocalizedStringResource("Not found", bundle: .macselectUI)
        case .noMatches: LocalizedStringResource("No matches", bundle: .macselectUI)
        case .noAccess: LocalizedStringResource("No access", bundle: .macselectUI)
        case .needsFullDiskAccess: LocalizedStringResource("Full Disk Access required", bundle: .macselectUI)
        case .needsRoot: LocalizedStringResource("Needs administrator rights", bundle: .macselectUI)
        case .systemProtected: LocalizedStringResource("Protected by the system", bundle: .macselectUI)
        case .stale(let days): LocalizedStringResource("Unchanged for \(days) days", bundle: .macselectUI)
        case .moved: LocalizedStringResource("Moved – accept?", bundle: .macselectUI)
        }
    }
}

extension RunOutcome {
    public var level: StatusLevel {
        switch self {
        case .succeeded: .ok
        case .succeededWithWarnings: .warning
        case .failed: .error
        case .cancelled: .info
        }
    }

    public var label: LocalizedStringResource {
        switch self {
        case .succeeded: LocalizedStringResource("Succeeded", bundle: .macselectUI)
        case .succeededWithWarnings: LocalizedStringResource("With warnings", bundle: .macselectUI)
        case .failed: LocalizedStringResource("Failed", bundle: .macselectUI)
        case .cancelled: LocalizedStringResource("Cancelled", bundle: .macselectUI)
        }
    }
}
