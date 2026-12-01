import SwiftUI

/// Menu bar commands of the main window; filled by work package B6.
struct MacselectCommands: Commands {
    var body: some Commands {
        SidebarCommands()
        InspectorCommands()
    }
}
