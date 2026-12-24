import Foundation

/// Rules for re-planning notifications while the app is closed.
public enum BackgroundRefresh {
    /// Must match `BGTaskSchedulerPermittedIdentifiers` in Support/Tracker-Info.plist.
    public static let identifier = "app.tracker.refresh"

    /// The soonest iOS is asked to wake the app again. iOS treats it as "not before", and often runs much later.
    public static func earliestBegin(now: Date) -> Date { now.addingTimeInterval(60 * 60) }

    /// Snoozed reminders aren't part of the plan, so re-planning must leave them pending.
    public static let snoozePrefix = "snooze-"
    public static func isReplannable(_ notificationID: String) -> Bool { !notificationID.hasPrefix(snoozePrefix) }
}
