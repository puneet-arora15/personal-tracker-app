import EventKit
import Foundation
import TrackerCore

/// Reads the "To Do" and "Groceries" lists in Apple Reminders, and removes what has been imported. Never touches another list.
final class ReminderService {
    static let shared = ReminderService()
    private let store = EKEventStore()

    var hasAccess: Bool { EKEventStore.authorizationStatus(for: .reminder) == .fullAccess }

    /// iOS asks once; after a refusal it can only be changed in iOS Settings.
    func requestAccess() async -> Bool { (try? await store.requestFullAccessToReminders()) ?? false }

    /// The open reminders of both lists, or nil when neither exists.
    func openReminders() async -> [ImportableReminder]? {
        let lists = store.calendars(for: .reminder).filter { ImportList(title: $0.title) != nil }
        guard !lists.isEmpty else { return nil }   // without a list, the search below would cover all of them
        let search = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: lists)
        return await withCheckedContinuation { done in
            store.fetchReminders(matching: search) { found in
                done.resume(returning: (found ?? []).compactMap(Self.importable))
            }
        }
    }

    /// Removes reminders for good. One that was finished, moved or edited since it was read is left for the next refresh.
    func remove(_ reminders: [ImportableReminder]) throws {
        for r in reminders {
            guard let found = store.calendarItem(withIdentifier: r.localID) as? EKReminder, !found.isCompleted, Self.importable(found) == r else { continue }
            try store.remove(found, commit: true)
        }
    }

    private static func importable(_ r: EKReminder) -> ImportableReminder? {
        guard let list = ImportList(title: r.calendar?.title ?? "") else { return nil }
        let alarms = r.alarms ?? []
        // An alarm without a fixed time goes with the due date, unless it is tied to a place or set for after that date.
        let keep = r.hasRecurrenceRules || alarms.contains { $0.structuredLocation != nil || ($0.absoluteDate == nil && $0.relativeOffset > 0) }
        return ImportableReminder(list: list, sharedID: r.calendarItemExternalIdentifier, localID: r.calendarItemIdentifier,
                                  title: r.title ?? "", notes: r.notes ?? "", due: r.dueDateComponents, priority: r.priority,
                                  alarms: alarms.compactMap(\.absoluteDate), keep: keep)
    }
}
