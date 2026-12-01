import Foundation

/// Waits until `condition` holds, yielding to other tasks; gives up after about two seconds.
func eventually(_ condition: () async -> Bool) async -> Bool {
    for _ in 0..<200 {
        if await condition() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return await condition()
}

/// An undo manager that groups explicitly, since tests have no run loop that closes event groups.
func makeUndoManager() -> UndoManager {
    let manager = UndoManager()
    manager.groupsByEvent = false
    return manager
}

/// Runs `action` inside one undo group.
func grouped(_ manager: UndoManager, _ action: () -> Void) {
    manager.beginUndoGrouping()
    action()
    manager.endUndoGrouping()
}
