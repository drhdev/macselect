import Foundation

/// Deep links into System Settings, opened only when the user clicks the matching button.
enum SystemSettingsPane: String, CaseIterable {
    case fullDiskAccess = "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
    case loginItems = "x-apple.systempreferences:com.apple.LoginItems-Settings.extension"
    case notifications = "x-apple.systempreferences:com.apple.Notifications-Settings.extension"

    var url: URL? { URL(string: rawValue) }
}
