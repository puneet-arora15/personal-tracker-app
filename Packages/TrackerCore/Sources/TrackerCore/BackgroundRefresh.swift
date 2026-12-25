import Foundation

/// Rules for re-planning notifications while the app is closed.
public enum BackgroundRefresh {
    /// Must match `BGTaskSchedulerPermittedIdentifiers` in Support/Tracker-Info.plist.
    public static let identifier = "app.tracker.refresh"

    /// The soonest iOS is asked to wake the app again. iOS treats it as "not before", and often runs much later.
    public static func earliestBegin(now: Date) -> Date { now.addingTimeInterval(60 * 60) }

    /// Snoozed reminders aren't part of the plan, so re-planning must leave them pending.
    public static let snoozePrefix = "snooze-"

    /// The end of a "What now?" timer. The user started it, so it isn't part of the plan either.
    public static let focusID = "focus"

    /// The pending notifications a new plan makes obsolete. Ones it plans again aren't listed, because adding them
    /// replaces them, so being cut off half-way loses nothing. `unloadedDays` are days the plan knows nothing
    /// about (the server could not be reached): what was planned for them stays.
    public static func obsolete(pending: [String], planned: [String], unloadedDays: Set<String> = []) -> [String] {
        let planned = Set(planned)
        return pending.filter { id in
            if id.hasPrefix(snoozePrefix) || id == focusID || planned.contains(id) { return false }
            guard let day = PlannedNotification.day(ofID: id) else { return true }
            return !unloadedDays.contains(day)
        }
    }
}
