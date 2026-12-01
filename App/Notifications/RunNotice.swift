import Foundation
import MacselectModel
import MacselectPorts

/// What a click on a notification does.
nonisolated enum NoticeLink: String, Sendable {
    /// Brings the app forward with the collection selected.
    case collection
    /// Opens Privacy & Security → Full Disk Access in System Settings.
    case fullDiskAccess
}

/// A notification about a run together with its click action.
nonisolated struct RunNotice: Hashable, Sendable {
    var notice: UserNotice
    var link: NoticeLink

    /// The notification for a finished run (concept §4.7), or `nil` when none should be shown: cancelled runs,
    /// automatic runs dropped because one was already running, and kinds the user switched off.
    ///
    /// An automatic run of a collection that asks for its password on every run ends with `passwordMissing`
    /// (E25); its notification asks the user to start the run themselves.
    static func make(
        for request: RunRequest, outcome: RunOutcome, preferences: AppSettings.Notifications
    ) -> RunNotice? {
        let name = request.collection.name
        let id = request.collection.id
        switch outcome {
        case .cancelled, .failed(.cancelled):
            return nil
        case .succeeded:
            guard preferences.onSuccess else { return nil }
            return RunNotice(
                notice: UserNotice(
                    kind: .success, title: String(localized: "Backup of “\(name)” finished"),
                    body: String(localized: "The disk image was written and verified."), collectionID: id),
                link: .collection)
        case .succeededWithWarnings:
            guard preferences.onWarning else { return nil }
            return RunNotice(
                notice: UserNotice(
                    kind: .warning, title: String(localized: "Backup of “\(name)” finished with warnings"),
                    body: String(localized: "Some entries were missing or outdated. The history shows which."),
                    collectionID: id),
                link: .collection)
        case .failed(let error):
            guard preferences.onError else { return nil }
            return failure(error, request: request)
        }
    }

    private static func failure(_ error: MacselectError, request: RunRequest) -> RunNotice? {
        let name = request.collection.name
        let id = request.collection.id
        switch error {
        case .alreadyRunning where !request.isUserInitiated:
            return nil
        case .passwordMissing where !request.isUserInitiated:
            return RunNotice(
                notice: UserNotice(
                    kind: .error, title: String(localized: "Password needed for “\(name)”"),
                    body: String(
                        localized:
                            "This collection asks for its password on every run, so it can't back up automatically. Open macselect and choose Back Up Now."
                    ), collectionID: id),
                link: .collection)
        default:
            let link: NoticeLink
            if case .fullDiskAccessRequired = error { link = .fullDiskAccess } else { link = .collection }
            return RunNotice(
                notice: UserNotice(
                    kind: .error, title: String(localized: "Backup of “\(name)” failed"),
                    body: body(for: error), collectionID: id),
                link: link)
        }
    }

    /// The error's message followed by its hint on what to do.
    private static func body(for error: MacselectError) -> String {
        let message = String(localized: error.message)
        guard let recovery = error.recovery else { return message }
        return message + " " + String(localized: recovery)
    }
}
