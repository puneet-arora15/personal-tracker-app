import EventKit
import Foundation
import TrackerCore

/// Reads the "Tracker" list in Apple Reminders. Never reads another list and never changes anything.
final class ReminderService {
    static let shared = ReminderService()
    private let store = EKEventStore()

    var hasAccess: Bool { EKEventStore.authorizationStatus(for: .reminder) == .fullAccess }

    /// iOS asks once; after a refusal it can only be changed in iOS Settings.
    func requestAccess() async -> Bool { (try? await store.requestFullAccessToReminders()) ?? false }

    /// The list's open reminders, or nil when there is no list with that name.
    func openReminders() async -> [ImportableReminder]? {
        let lists = store.calendars(for: .reminder).filter { ReminderImport.isTrackerList($0.title) }
        guard !lists.isEmpty else { return nil }   // without a list, the search below would cover all of them
        let search = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: lists)
        return await withCheckedContinuation { done in
            store.fetchReminders(matching: search) { found in
                done.resume(returning: (found ?? []).map {
                    ImportableReminder(sharedID: $0.calendarItemExternalIdentifier, localID: $0.calendarItemIdentifier, title: $0.title ?? "",
                                       notes: $0.notes ?? "", due: $0.dueDateComponents, priority: $0.priority)
                })
            }
        }
    }
}
