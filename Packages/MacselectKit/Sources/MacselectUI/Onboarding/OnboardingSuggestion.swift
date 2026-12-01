import Foundation
import MacselectModel

/// A suggestion card in the "What?" step: typical important files, addable with one click (concept §6.3).
enum OnboardingSuggestion: String, CaseIterable, Identifiable, Hashable, Sendable {
    case sshKeys
    case enpassExport
    case dotfiles

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .sshKeys: LocalizedStringResource("SSH Keys", bundle: .macselectUI)
        case .enpassExport: LocalizedStringResource("Enpass Export", bundle: .macselectUI)
        case .dotfiles: LocalizedStringResource("Dotfiles", bundle: .macselectUI)
        }
    }

    var detail: LocalizedStringResource {
        switch self {
        case .sshKeys: LocalizedStringResource("Your keys and settings in ~/.ssh", bundle: .macselectUI)
        case .enpassExport:
            LocalizedStringResource("Always the newest Enpass export in Documents", bundle: .macselectUI)
        case .dotfiles: LocalizedStringResource("Shell and Git configuration", bundle: .macselectUI)
        }
    }

    var symbolName: String {
        switch self {
        case .sshKeys: "key.fill"
        case .enpassExport: "lock.doc.fill"
        case .dotfiles: "terminal.fill"
        }
    }

    /// Paths, abbreviated with `~`, whose presence makes this suggestion useful on this Mac.
    var candidatePaths: [String] {
        switch self {
        case .sshKeys: ["~/.ssh"]
        case .enpassExport: ["~/Documents"]
        case .dotfiles: ["~/.zshrc", "~/.zprofile", "~/.bash_profile", "~/.gitconfig"]
        }
    }

    /// The tree nodes this card adds.
    /// - Parameter existingPaths: the candidate paths that exist on this Mac.
    /// - Returns: the nodes, or an empty list when nothing of it exists.
    func nodes(existingPaths: Set<String>) -> [TreeNode] {
        let present = candidatePaths.filter(existingPaths.contains)
        guard !present.isEmpty else { return [] }
        switch self {
        case .sshKeys:
            return [.item(ItemNode(source: SourceRef(path: "~/.ssh"), exclude: ["*.sock"]))]
        case .enpassExport:
            let rule = Rule(
                source: SourceRef(path: "~/Documents"), patterns: ["Enpass*.json"], selection: .newest(1),
                maxAgeDays: 30)
            return [.rule(RuleNode(label: String(localized: title), rule: rule))]
        case .dotfiles:
            let items = present.map { TreeNode.item(ItemNode(source: SourceRef(path: $0))) }
            return [.folder(FolderNode(name: String(localized: title), children: items))]
        }
    }
}
