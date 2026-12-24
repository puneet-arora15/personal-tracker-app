import EventKit
import Foundation
import TrackerCore

/// Reads the "To Do" and "Groceries" lists in Apple Reminders. Never reads another list and never changes anything.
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
                done.resume(returning: (found ?? []).compactMap { r -> ImportableReminder? in
                    guard let list = ImportList(title: r.calendar?.title ?? "") else { return nil }
                    return ImportableReminder(list: list, sharedID: r.calendarItemExternalIdentifier, localID: r.calendarItemIdentifier,
                                              title: r.title ?? "", notes: r.notes ?? "", due: r.dueDateComponents, priority: r.priority)
                })
            }
        }
    }
}
