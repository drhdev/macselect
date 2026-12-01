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
        case .ok: LocalizedStringResource("In Ordnung", bundle: .macselectUI)
        case .info: LocalizedStringResource("Hinweis", bundle: .macselectUI)
        case .warning: LocalizedStringResource("Warnung", bundle: .macselectUI)
        case .error: LocalizedStringResource("Fehler", bundle: .macselectUI)
        case .running: LocalizedStringResource("Läuft", bundle: .macselectUI)
        }
    }
}

// MARK: - Model mappings

extension EntryStatus {
    public var level: StatusLevel {
        switch self {
        case .ok: .ok
        case .needsRoot: .info
        case .stale, .noMatches: .warning
        case .missing, .noAccess, .needsFullDiskAccess, .systemProtected: .error
        }
    }

    /// Text shown next to an entry in the target tree.
    public var label: LocalizedStringResource {
        switch self {
        case .ok: LocalizedStringResource("In Ordnung", bundle: .macselectUI)
        case .missing: LocalizedStringResource("Nicht gefunden", bundle: .macselectUI)
        case .noMatches: LocalizedStringResource("Keine Treffer", bundle: .macselectUI)
        case .noAccess: LocalizedStringResource("Kein Zugriff", bundle: .macselectUI)
        case .needsFullDiskAccess: LocalizedStringResource("Festplattenvollzugriff nötig", bundle: .macselectUI)
        case .needsRoot: LocalizedStringResource("Braucht Administratorrechte", bundle: .macselectUI)
        case .systemProtected: LocalizedStringResource("Vom System geschützt", bundle: .macselectUI)
        case .stale(let days): LocalizedStringResource("Seit \(days) Tagen unverändert", bundle: .macselectUI)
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
        case .succeeded: LocalizedStringResource("Erfolgreich", bundle: .macselectUI)
        case .succeededWithWarnings: LocalizedStringResource("Mit Warnungen", bundle: .macselectUI)
        case .failed: LocalizedStringResource("Fehlgeschlagen", bundle: .macselectUI)
        case .cancelled: LocalizedStringResource("Abgebrochen", bundle: .macselectUI)
        }
    }
}
