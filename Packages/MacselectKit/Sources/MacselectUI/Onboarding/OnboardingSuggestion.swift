import Foundation
import MacselectModel

/// A template card in the "What?" step: typical "forgotten" locations, addable with one click
/// (concept §4.2, §6.3). A card is offered only when at least one of its paths exists on this Mac.
enum OnboardingSuggestion: String, CaseIterable, Identifiable, Hashable, Sendable {
    case sshKeys
    case gnuPG
    case dotfiles
    case shellHistory
    case enpassExport
    case vpnProfiles
    case licenseFiles
    case appPreferences

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .sshKeys: LocalizedStringResource("SSH Keys", bundle: .macselectUI)
        case .gnuPG: LocalizedStringResource("GnuPG Keys", bundle: .macselectUI)
        case .dotfiles: LocalizedStringResource("Dotfiles", bundle: .macselectUI)
        case .shellHistory: LocalizedStringResource("Shell History", bundle: .macselectUI)
        case .enpassExport: LocalizedStringResource("Enpass Export", bundle: .macselectUI)
        case .vpnProfiles: LocalizedStringResource("VPN Profiles", bundle: .macselectUI)
        case .licenseFiles: LocalizedStringResource("License Files", bundle: .macselectUI)
        case .appPreferences: LocalizedStringResource("App Settings", bundle: .macselectUI)
        }
    }

    var detail: LocalizedStringResource {
        switch self {
        case .sshKeys: LocalizedStringResource("Your keys and settings in ~/.ssh", bundle: .macselectUI)
        case .gnuPG: LocalizedStringResource("Your keyring and trust settings in ~/.gnupg", bundle: .macselectUI)
        case .dotfiles: LocalizedStringResource("Shell and Git configuration", bundle: .macselectUI)
        case .shellHistory: LocalizedStringResource("Commands you typed in zsh and bash", bundle: .macselectUI)
        case .enpassExport:
            LocalizedStringResource("Always the newest Enpass export in Documents", bundle: .macselectUI)
        case .vpnProfiles: LocalizedStringResource("Tunnelblick, OpenVPN and Viscosity profiles", bundle: .macselectUI)
        case .licenseFiles: LocalizedStringResource("Your folder of software licenses", bundle: .macselectUI)
        case .appPreferences: LocalizedStringResource("Settings files of apps you choose", bundle: .macselectUI)
        }
    }

    var symbolName: String {
        switch self {
        case .sshKeys: "key.fill"
        case .gnuPG: "signature"
        case .dotfiles: "terminal.fill"
        case .shellHistory: "clock.arrow.circlepath"
        case .enpassExport: "lock.doc.fill"
        case .vpnProfiles: "network.badge.shield.half.filled"
        case .licenseFiles: "checkmark.seal.fill"
        case .appPreferences: "slider.horizontal.3"
        }
    }

    /// The files and folders a card can add.
    struct Source: Hashable, Sendable {
        /// Abbreviated with `~`.
        let path: String
        /// Name inside the image, when the original name says too little.
        var rename: String?
        var exclude: [ExcludePattern] = []
    }

    /// Every location of this card, in order of preference.
    var sources: [Source] {
        switch self {
        case .sshKeys:
            [Source(path: "~/.ssh", exclude: ["*.sock", "agent.*"])]
        case .gnuPG:
            [Source(path: "~/.gnupg", exclude: ["S.*", "*.lock", ".#lk*", "random_seed"])]
        case .dotfiles:
            [
                "~/.zshrc", "~/.zprofile", "~/.zshenv", "~/.bashrc", "~/.bash_profile", "~/.profile",
                "~/.gitconfig", "~/.gitignore_global", "~/.vimrc", "~/.tmux.conf",
            ].map { Source(path: $0) }
        case .shellHistory:
            ["~/.zsh_history", "~/.bash_history"].map { Source(path: $0) }
        case .enpassExport:
            ["~/Documents/Enpass Exports", "~/Documents/Enpass", "~/Documents"].map { Source(path: $0) }
        case .vpnProfiles:
            [
                Source(path: "~/Library/Application Support/Tunnelblick/Configurations", rename: "Tunnelblick"),
                Source(path: "~/Library/Application Support/OpenVPN Connect/profiles", rename: "OpenVPN Connect"),
                Source(path: "~/Library/Application Support/Viscosity/OpenVPN", rename: "Viscosity"),
            ]
        case .licenseFiles:
            [
                "~/Documents/Licenses", "~/Documents/License Keys", "~/Documents/Software Licenses",
                "~/Documents/Lizenzen",
            ].map { Source(path: $0) }
        case .appPreferences:
            AppPreferenceCandidate.all.map { Source(path: $0.path) }
        }
    }

    /// Paths, abbreviated with `~`, whose presence makes this suggestion useful on this Mac.
    var candidatePaths: [String] { sources.map(\.path) }

    /// The tree nodes this card adds.
    /// - Parameters:
    ///   - existingPaths: the candidate paths that exist on this Mac.
    ///   - selectedPaths: for `appPreferences`, the settings files the user picked; `nil` takes all.
    /// - Returns: the nodes, or an empty list when nothing of it exists.
    func nodes(existingPaths: Set<String>, selectedPaths: Set<String>? = nil) -> [TreeNode] {
        let present = sources.filter { existingPaths.contains($0.path) && selectedPaths?.contains($0.path) != false }
        guard let first = present.first else { return [] }
        switch self {
        case .sshKeys, .gnuPG:
            return [Self.item(first)]
        case .enpassExport:
            // A dedicated export folder holds nothing else; in Documents only Enpass files count.
            let patterns = first.path == "~/Documents" ? ["Enpass*.json", "Enpass*.csv"] : ["*.json", "*.csv"]
            let rule = Rule(
                source: SourceRef(path: first.path), patterns: patterns, selection: .newest(1), maxAgeDays: 30)
            return [.rule(RuleNode(label: String(localized: title), rule: rule))]
        case .dotfiles, .shellHistory, .vpnProfiles, .licenseFiles, .appPreferences:
            return [.folder(FolderNode(name: String(localized: title), children: present.map(Self.item)))]
        }
    }

    private static func item(_ source: Source) -> TreeNode {
        .item(ItemNode(source: SourceRef(path: source.path), exclude: source.exclude, rename: source.rename))
    }
}
