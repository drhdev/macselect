import AppKit
import os

/// Dropping files onto the menu bar icon (concept §6.4: "Drag files onto the menu bar icon → choose which
/// collection they should go to").
///
/// `MenuBarExtra` gives no access to its status item, so this installs a transparent overlay view into the
/// button of the app's own status bar window. The overlay accepts only file drags; `hitTest` returns `nil`,
/// so clicks still reach the button and open the menu as before. AppKit, because SwiftUI has no drop
/// destination on a status item. Verified on the Mac in Phase T.
public final class MenuBarDropTarget {
    private static let logger = Logger(subsystem: "local.macselect", category: "services")
    /// AppKit's private class of status item windows; matched by name, nothing private is called.
    private static let statusBarWindowClassName = "NSStatusBarWindow"
    /// The status window appears shortly after launch; look again a few times, then give up.
    private static let retryDelays: [Duration] = [.milliseconds(250), .seconds(1), .seconds(3)]

    private let intake: ExternalSourceIntake
    private weak var overlay: MenuBarDropView?
    private var installTask: Task<Void, Never>?

    public init(intake: ExternalSourceIntake) {
        self.intake = intake
    }

    /// Convenience for the app delegate: the chooser pops up below the menu bar icon.
    public convenience init(appModel: AppModel) {
        let anchor = AnchorBox()
        self.init(
            intake: ExternalSourceIntake(
                appModel: appModel,
                chooser: { options in await CollectionChooserMenu.choose(from: options, below: anchor.view) },
                editor: { [weak appModel] in appModel?.openEditor },
                undoManager: { [weak appModel] in appModel?.openEditor?.undoManager }))
        self.anchor = anchor
    }

    private var anchor: AnchorBox?

    /// Installs the overlay once the status item exists. Safe to call again, e.g. after the menu bar extra
    /// was hidden and shown; an installed overlay is kept.
    public func install() {
        installTask?.cancel()
        if attach() { return }
        installTask = Task { [weak self] in
            for delay in Self.retryDelays {
                try? await Task.sleep(for: delay, tolerance: .milliseconds(100))
                guard !Task.isCancelled, let self else { return }
                if self.attach() { return }
            }
            Self.logger.notice("Menu bar icon not found; dropping files onto it is unavailable")
        }
    }

    /// Removes the overlay, e.g. before quitting.
    public func uninstall() {
        installTask?.cancel()
        overlay?.removeFromSuperview()
    }

    /// Adds the overlay to the status button; `true` when it is (already) in place.
    private func attach() -> Bool {
        if let overlay, overlay.window != nil { return true }
        let statusWindow = NSApp.windows.first {
            String(describing: type(of: $0)) == Self.statusBarWindowClassName
        }
        guard let button = statusWindow?.contentView else { return false }
        let view = MenuBarDropView(frame: button.bounds, intake: intake)
        view.autoresizingMask = [.width, .height]
        button.addSubview(view)
        overlay = view
        anchor?.view = button
        Self.logger.info("Drop target installed on the menu bar icon")
        return true
    }

    /// Holds the view the chooser pops up below; filled once the overlay is installed.
    private final class AnchorBox {
        weak var view: NSView?
    }
}

/// The transparent drop overlay on the menu bar icon.
final class MenuBarDropView: NSView {
    private let intake: ExternalSourceIntake

    init(frame: NSRect, intake: ExternalSourceIntake) {
        self.intake = intake
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL])
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    // MARK: Clicks pass through

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    // MARK: NSDraggingDestination

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        accepts(sender) ? .copy : []
    }

    override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
        accepts(sender) ? .copy : []
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        let urls = PasteboardFileURLs.read(from: sender.draggingPasteboard)
        guard !urls.isEmpty, intake.acceptsFiles else { return false }
        let intake = intake
        // The chooser menu must not open inside the drag session; start it on the next turn.
        Task(priority: .userInitiated) {
            await intake.receive(urls)
        }
        return true
    }

    private func accepts(_ sender: any NSDraggingInfo) -> Bool {
        intake.acceptsFiles && PasteboardFileURLs.containsFiles(sender.draggingPasteboard)
    }
}
