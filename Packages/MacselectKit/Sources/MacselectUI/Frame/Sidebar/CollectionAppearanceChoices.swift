import Foundation
import MacselectModel

/// The symbols and colors a collection can get in the sidebar (concept §6.2: "a selectable symbol + color,
/// like Reminders lists"). Every choice has a name for VoiceOver, so nothing is conveyed by color alone.
enum CollectionAppearanceChoices {
    /// One selectable SF Symbol with its spoken name.
    struct Symbol: Identifiable, Sendable {
        var id: String { name }
        /// SF Symbol name, stored in `BackupCollection.symbol`.
        let name: String
        let title: LocalizedStringResource
    }

    /// Symbols for typical backup collections, in display order.
    static let symbols: [Symbol] = [
        Symbol(name: "archivebox", title: LocalizedStringResource("Archive", bundle: .macselectUI)),
        Symbol(name: "key.fill", title: LocalizedStringResource("Key", bundle: .macselectUI)),
        Symbol(name: "lock.shield", title: LocalizedStringResource("Shield", bundle: .macselectUI)),
        Symbol(name: "terminal", title: LocalizedStringResource("Terminal", bundle: .macselectUI)),
        Symbol(name: "gearshape", title: LocalizedStringResource("Gear", bundle: .macselectUI)),
        Symbol(name: "doc.text", title: LocalizedStringResource("Document", bundle: .macselectUI)),
        Symbol(name: "folder", title: LocalizedStringResource("Folder", bundle: .macselectUI)),
        Symbol(name: "envelope", title: LocalizedStringResource("Mail", bundle: .macselectUI)),
        Symbol(name: "photo", title: LocalizedStringResource("Photo", bundle: .macselectUI)),
        Symbol(name: "music.note", title: LocalizedStringResource("Music", bundle: .macselectUI)),
        Symbol(name: "book", title: LocalizedStringResource("Book", bundle: .macselectUI)),
        Symbol(name: "briefcase", title: LocalizedStringResource("Briefcase", bundle: .macselectUI)),
        Symbol(name: "house", title: LocalizedStringResource("House", bundle: .macselectUI)),
        Symbol(name: "person", title: LocalizedStringResource("Person", bundle: .macselectUI)),
        Symbol(name: "externaldrive", title: LocalizedStringResource("Drive", bundle: .macselectUI)),
        Symbol(name: "server.rack", title: LocalizedStringResource("Server", bundle: .macselectUI)),
        Symbol(
            name: "chevron.left.forwardslash.chevron.right",
            title: LocalizedStringResource("Code", bundle: .macselectUI)),
        Symbol(name: "star", title: LocalizedStringResource("Star", bundle: .macselectUI)),
        Symbol(name: "heart", title: LocalizedStringResource("Heart", bundle: .macselectUI)),
        Symbol(name: "creditcard", title: LocalizedStringResource("Card", bundle: .macselectUI)),
    ]

    /// The symbols to offer for a collection: the list above, with a symbol set elsewhere (e.g. by a template
    /// or an imported file) kept in front so the current choice is always visible.
    static func symbols(including current: String) -> [Symbol] {
        guard !current.isEmpty, !symbols.contains(where: { $0.name == current }) else { return symbols }
        return [Symbol(name: current, title: LocalizedStringResource("Current Symbol", bundle: .macselectUI))] + symbols
    }

    /// Spoken name of a collection color.
    static func title(of color: CollectionColor) -> LocalizedStringResource {
        switch color {
        case .blue: LocalizedStringResource("Blue", bundle: .macselectUI)
        case .purple: LocalizedStringResource("Purple", bundle: .macselectUI)
        case .pink: LocalizedStringResource("Pink", bundle: .macselectUI)
        case .red: LocalizedStringResource("Red", bundle: .macselectUI)
        case .orange: LocalizedStringResource("Orange", bundle: .macselectUI)
        case .yellow: LocalizedStringResource("Yellow", bundle: .macselectUI)
        case .green: LocalizedStringResource("Green", bundle: .macselectUI)
        case .teal: LocalizedStringResource("Teal", bundle: .macselectUI)
        case .gray: LocalizedStringResource("Gray", bundle: .macselectUI)
        }
    }
}
