import AppKit
import MacselectModel

/// The pop-up menu "Add to Collection ▸ …" shown when files arrive from outside the window and several
/// collections exist. AppKit, because SwiftUI cannot pop up a menu at an arbitrary place outside a view.
enum CollectionChooserMenu {
    /// Pops up the menu below `view` (the menu bar icon) or at the mouse pointer and returns the pick.
    static func choose(from options: [CollectionChoice.Option], below view: NSView? = nil) async -> CollectionID? {
        let menu = NSMenu(title: String(localized: LocalizedStringResource("Add to Collection", bundle: .macselectUI)))
        menu.autoenablesItems = false
        let header = NSMenuItem.sectionHeader(
            title: String(localized: LocalizedStringResource("Add to Collection", bundle: .macselectUI)))
        menu.addItem(header)
        let target = MenuTarget()
        for option in options {
            let item = NSMenuItem(title: option.name, action: #selector(MenuTarget.pick(_:)), keyEquivalent: "")
            item.target = target
            item.representedObject = option.id.description
            item.state = option.isSelected ? .on : .off
            menu.addItem(item)
        }
        // `popUp` runs the menu modally and returns after it closes, with the pick recorded in `target`.
        if let view {
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: view.bounds.minY - 4), in: view)
        } else {
            menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        }
        await Task.yield()
        return target.pickedID.flatMap { picked in options.first { $0.id.description == picked }?.id }
    }

    /// Receives the menu action; kept alive by the local variable while the menu is open.
    private final class MenuTarget: NSObject {
        var pickedID: String?

        @objc func pick(_ sender: NSMenuItem) {
            pickedID = sender.representedObject as? String
        }
    }
}
