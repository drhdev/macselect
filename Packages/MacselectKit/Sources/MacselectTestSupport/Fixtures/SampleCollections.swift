import Foundation
import MacselectModel

/// Ready-made collections for tests and previews (concept §3 examples).
public enum SampleCollections {
    /// The Enpass case: the newest three vault backups plus the settings file.
    public static let enpass = BackupCollection(
        name: "Enpass",
        symbol: "key.fill",
        color: .blue,
        tree: [
            .rule(
                RuleNode(
                    label: "Neueste 3 Tresor-Sicherungen",
                    rule: Rule(
                        source: SourceRef(path: "~/Documents/Enpass/Backups"),
                        patterns: ["*.enpassbackup"],
                        selection: .newest(3)))),
            .item(ItemNode(source: SourceRef(path: "~/Library/Preferences/in.sinew.Enpass-Desktop.plist"))),
        ],
        destinations: [
            Destination(kind: .localFolder(SourceRef(path: "~/Backups")), retention: .keepLast(5))
        ],
        triggers: [.manual, .schedule(Schedule(frequency: .daily, time: TimeOfDay(hour: 20, minute: 0)))]
    )

    /// Dotfiles grouped in a folder, with an exclude pattern.
    public static let dotfiles = BackupCollection(
        name: "Dotfiles",
        symbol: "terminal",
        color: .green,
        tree: [
            .folder(
                FolderNode(
                    name: "Shell",
                    children: [
                        .item(ItemNode(source: SourceRef(path: "~/.zshrc"))),
                        .item(ItemNode(source: SourceRef(path: "~/.gitconfig"))),
                    ])),
            .item(ItemNode(source: SourceRef(path: "~/.ssh"), exclude: ["*.sock"])),
        ],
        destinations: [
            Destination(
                kind: .removableVolume(
                    volumeUUID: "00000000-0000-0000-0000-00000000AAAA", subfolder: "macselect",
                    ejectAfterRun: true))
        ],
        triggers: [.volumeMount(volumeUUID: "00000000-0000-0000-0000-00000000AAAA")]
    )

    /// A collection with many items, for list performance.
    public static func large(itemCount: Int = 500) -> BackupCollection {
        BackupCollection(
            name: "Groß",
            tree: (0..<itemCount).map { .item(ItemNode(source: SourceRef(path: "~/Documents/Datei-\($0).txt"))) },
            destinations: [
                Destination(kind: .localFolder(SourceRef(path: "~/Backups/Groß")), retention: .keepAll)
            ]
        )
    }

    /// All samples for the sidebar preview.
    public static var all: [BackupCollection] { [enpass, dotfiles, large(itemCount: 20)] }
}
