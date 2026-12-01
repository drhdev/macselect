import AppKit
import os

/// The Services menu provider "Add to macselect" (concept §4.2, Finder → Services). The entry is declared in
/// `Config/App-Info.plist` (`NSServices`, message `addToMacselect`, send types `public.item`); AppKit calls
/// `addToMacselect(_:userData:error:)` on the object set as `NSApp.servicesProvider`.
///
/// AppKit, because the Services menu has no SwiftUI equivalent (CLAUDE.md §3).
public final class MacselectServicesProvider: NSObject {
    private static let logger = Logger(subsystem: "local.macselect", category: "services")

    private let intake: ExternalSourceIntake

    public init(intake: ExternalSourceIntake) {
        self.intake = intake
    }

    /// Convenience for the app delegate: chooser at the mouse pointer, linked with the open editor.
    public convenience init(appModel: AppModel) {
        self.init(
            intake: ExternalSourceIntake(
                appModel: appModel,
                chooser: { options in await CollectionChooserMenu.choose(from: options) },
                editor: { [weak appModel] in appModel?.openEditor },
                undoManager: { [weak appModel] in appModel?.openEditor?.undoManager }))
    }

    /// Selector `addToMacselect:userData:error:`, matching `NSMessage = addToMacselect`.
    @objc public func addToMacselect(
        _ pasteboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>
    ) {
        let urls = PasteboardFileURLs.read(from: pasteboard)
        guard !urls.isEmpty else {
            error.pointee =
                String(
                    localized: LocalizedStringResource(
                        "Only files and folders can be added to macselect.", bundle: .macselectUI)) as NSString
            return
        }
        guard intake.acceptsFiles || !intake.appModel.isLoaded else {
            error.pointee =
                String(
                    localized: LocalizedStringResource(
                        "Create a collection in macselect first, then add files to it.", bundle: .macselectUI))
                as NSString
            return
        }
        let intake = intake
        Task(priority: .userInitiated) {
            let outcome = await intake.receive(urls)
            Self.logger.info("Services request handled: \(String(describing: outcome), privacy: .private)")
        }
    }
}
