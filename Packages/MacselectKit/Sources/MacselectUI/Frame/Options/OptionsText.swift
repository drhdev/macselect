import Foundation
import MacselectModel

/// Explanations below the option pickers, in everyday language without technical terms (concept §6.1
/// principle 6). Pure functions, so they are testable.
enum OptionsText {
    /// What the chosen image type means and when it fits (concept §12.2).
    static func modeFooter(_ mode: Action.Mode) -> LocalizedStringResource {
        switch mode {
        case .newImageEachRun:
            LocalizedStringResource(
                "Each backup is a separate, compressed image. Best for up to a few GB, such as passwords and keys.",
                bundle: .macselectUI)
        case .continuousSparsebundle:
            LocalizedStringResource(
                "One encrypted archive stays at the destination and only changes are copied. Best for large collections such as documents or photos.",
                bundle: .macselectUI)
        }
    }

    /// What compression and the check after backing up do.
    static func qualityFooter(compression: Action.Compression, verification: Action.Verification)
        -> LocalizedStringResource
    {
        switch (compression, verification) {
        case (.automatic, .full):
            LocalizedStringResource(
                "Files that are already compressed, such as photos and videos, are not compressed again. After each backup, the image and every file in it are checked.",
                bundle: .macselectUI)
        case (.automatic, .quick):
            LocalizedStringResource(
                "Files that are already compressed, such as photos and videos, are not compressed again. After each backup, the image is checked.",
                bundle: .macselectUI)
        case (.automatic, .off):
            LocalizedStringResource(
                "Files that are already compressed, such as photos and videos, are not compressed again. Without a check, damaged backups may go unnoticed.",
                bundle: .macselectUI)
        case (_, .full):
            LocalizedStringResource(
                "After each backup, the image and every file in it are checked.", bundle: .macselectUI)
        case (_, .quick):
            LocalizedStringResource("After each backup, the image is checked.", bundle: .macselectUI)
        case (_, .off):
            LocalizedStringResource(
                "Without a check, damaged backups may go unnoticed.", bundle: .macselectUI)
        }
    }

    /// Example of where an item dropped onto the image root lands.
    static func rootDropFooter(_ rootDrop: MacselectModel.Layout.RootDrop, home: URL) -> LocalizedStringResource {
        let example = home.appending(path: ".ssh").path(percentEncoded: false).trimmingPrefix("/")
        switch rootDrop {
        case .flat:
            return LocalizedStringResource(
                "“~/.ssh” lands in the image as “.ssh”. Items in your own folders are not affected.",
                bundle: .macselectUI)
        case .originalPath:
            return LocalizedStringResource(
                "“~/.ssh” lands in the image as “\(String(example))”, so you can see where it belongs. Items in your own folders are not affected.",
                bundle: .macselectUI)
        }
    }
}
