import AppKit
import MacselectModel
import MacselectUI
import UserNotifications

/// Answers clicks on macselect's notifications and decides how they appear while the app is in front.
final class NotificationResponder: NSObject, UNUserNotificationCenterDelegate {
    /// Privacy & Security → Full Disk Access in System Settings.
    static let fullDiskAccessSettings = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")

    private let appModel: AppModel

    init(appModel: AppModel) {
        self.appModel = appModel
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        // A success stays in Notification Center only; the window already shows the result.
        notification.request.content.interruptionLevel == .passive ? [.list] : [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier else { return }
        let userInfo = response.notification.request.content.userInfo
        let link = (userInfo[UserNotificationNotifier.UserInfoKey.link] as? String).flatMap(NoticeLink.init)
        let collectionID = (userInfo[UserNotificationNotifier.UserInfoKey.collectionID] as? String)
            .flatMap(CollectionID.init(string:))
        await open(link ?? .collection, collectionID: collectionID)
    }

    private func open(_ link: NoticeLink, collectionID: CollectionID?) {
        switch link {
        case .fullDiskAccess:
            if let url = Self.fullDiskAccessSettings { NSWorkspace.shared.open(url) }
        case .collection:
            if let collectionID, appModel.collections.contains(where: { $0.id == collectionID }) {
                appModel.selectedCollectionID = collectionID
            }
            NSApplication.shared.activate()
            if let window = NSApplication.shared.windows.first(where: { $0.canBecomeMain && $0.isVisible }) {
                window.makeKeyAndOrderFront(nil)
            } else {
                appModel.openMainWindow?()
            }
        }
    }
}
