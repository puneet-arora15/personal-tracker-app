import Foundation

/// Going through tasks from earlier days one at a time, instead of listing them as overdue.
public enum CatchUp {
    public enum Choice: Hashable, Sendable { case today, tomorrow, later, done, drop }

    /// Open tasks whose day has passed, oldest first.
    public static func tasks(_ todos: [Todo], today: String) -> [Todo] {
        TodoGroup.byDue(todos.filter { $0.isOverdue(today: today) })
    }

    /// Offered once a day. `lastOffered` is the day it was last opened or put off.
    public static func isOffered(_ todos: [Todo], today: String, lastOffered: String) -> Bool {
        lastOffered != today && todos.contains { $0.isOverdue(today: today) }
    }

    /// The task's new date, "" for none; nil when the choice doesn't change it.
    public static func due(for choice: Choice, today: String, calendar: Calendar = .current) -> String? {
        switch choice {
        case .today: return today
        case .tomorrow: return DateKey.adding(days: 1, to: today, calendar: calendar)
        case .later: return ""
        case .done, .drop: return nil
        }
    }
}
