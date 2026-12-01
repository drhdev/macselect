import Foundation
import MacselectPorts
import UserNotifications

/// Posts notifications through `UNUserNotificationCenter` (port `Notifying`, concept §4.7).
///
/// Permission is requested only from `requestAuthorization()`, which the settings call when the user switches a
/// notification on; posting never triggers the system prompt and is skipped while permission is missing.
nonisolated struct UserNotificationNotifier: Notifying {
    /// `userInfo` keys of posted notifications, read back by `NotificationResponder`.
    enum UserInfoKey {
        static let collectionID = "collectionID"
        static let link = "link"
    }

    func requestAuthorization() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        } catch {
            AppLog.notifications.error("Notification permission request failed: \(error, privacy: .public)")
            return false
        }
    }

    func post(_ notice: UserNotice) async {
        await post(notice, link: .collection)
    }

    /// Posts `notice`; a click performs `link`.
    func post(_ notice: UserNotice, link: NoticeLink) async {
        let center = UNUserNotificationCenter.current()
        let status = await center.notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional else {
            AppLog.notifications.debug("Notification skipped, permission status \(status.rawValue, privacy: .public)")
            return
        }
        let content = UNMutableNotificationContent()
        content.title = notice.title
        content.body = notice.body
        var userInfo: [String: String] = [UserInfoKey.link: link.rawValue]
        if let id = notice.collectionID {
            content.threadIdentifier = id.description
            userInfo[UserInfoKey.collectionID] = id.description
        }
        content.userInfo = userInfo
        switch notice.kind {
        case .success:
            content.interruptionLevel = .passive
        case .warning, .error:
            content.interruptionLevel = .active
            content.sound = .default
        }
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        do {
            try await center.add(request)
        } catch {
            AppLog.notifications.error("Posting a notification failed: \(error, privacy: .public)")
        }
    }
}
