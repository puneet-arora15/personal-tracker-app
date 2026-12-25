import Foundation
import TrackerCore
import UserNotifications

/// Schedules the planner's local notifications and handles taps and the Done / Snooze buttons.
/// Local notifications need no push server and work with a free Apple ID.
final class NotificationService: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationService()
    private let center = UNUserNotificationCenter.current()

    static let blockCategory = "BLOCK"
    static let reminderCategory = "REMINDER"   // a block with nothing to mark done
    static let doneAction = "DONE"
    static let snoozeAction = "SNOOZE"

    func setUp() {
        center.delegate = self
        let done = UNNotificationAction(identifier: Self.doneAction, title: "Mark done", options: [])
        let snooze = UNNotificationAction(identifier: Self.snoozeAction, title: "Snooze 10 min", options: [])
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Self.blockCategory, actions: [done, snooze], intentIdentifiers: [], options: []),
            UNNotificationCategory(identifier: Self.reminderCategory, actions: [snooze], intentIdentifiers: [], options: []),
        ])
    }

    func requestPermission() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    func authorizationStatus() async -> UNAuthorizationStatus { await center.notificationSettings().authorizationStatus }

    /// Everything, snoozed ones included.
    func removeAll() { center.removeAllPendingNotificationRequests() }

    /// Replaces the planned notifications with [planned]; see `BackgroundRefresh.obsolete` for what stays.
    func replan(with planned: [PlannedNotification], unloadedDays: Set<String>) async {
        let pending = await center.pendingNotificationRequests().map(\.identifier)
        center.removePendingNotificationRequests(withIdentifiers:
            BackgroundRefresh.obsolete(pending: pending, planned: planned.map(\.id), unloadedDays: unloadedDays))
        let status = await authorizationStatus()
        guard status == .authorized || status == .provisional else { return }
        for n in planned {
            let content = UNMutableNotificationContent()
            content.title = n.title
            content.body = n.body
            content.sound = .default
            content.threadIdentifier = n.date
            if n.kind == .blockStart { content.categoryIdentifier = n.pendingItems.isEmpty ? Self.reminderCategory : Self.blockCategory }
            content.userInfo = Self.userInfo(for: n)
            let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: n.fire)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: n.id, content: content, trigger: trigger))
        }
    }

    /// One alert when a "What now?" timer ends; nil takes it away.
    func setFocusEnd(_ timer: FocusTimer?) async {
        center.removePendingNotificationRequests(withIdentifiers: [BackgroundRefresh.focusID])
        guard let timer, timer.end > Date() else { return }
        let content = UNMutableNotificationContent()
        content.title = "Time's up"
        content.body = "\(timer.title). Done, or five more minutes?"
        content.sound = .default
        content.userInfo = ["kind": BackgroundRefresh.focusID]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(timer.end.timeIntervalSinceNow, 1), repeats: false)
        try? await center.add(UNNotificationRequest(identifier: BackgroundRefresh.focusID, content: content, trigger: trigger))
    }

    func scheduleTest() async {
        let content = UNMutableNotificationContent()
        content.title = "Tracker"
        content.body = "Notifications are working."
        content.sound = .default
        try? await center.add(UNNotificationRequest(identifier: "test", content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)))
    }

    // MARK: payload

    static func userInfo(for n: PlannedNotification) -> [AnyHashable: Any] {
        var info: [AnyHashable: Any] = ["date": n.date, "dow": n.dow, "kind": n.kind.rawValue]
        if let id = n.blockID { info["blockID"] = id }
        if let data = try? JSONEncoder().encode(n.pendingItems), let s = String(data: data, encoding: .utf8) { info["items"] = s }
        return info
    }

    // MARK: UNUserNotificationCenterDelegate

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        if info["kind"] as? String == BackgroundRefresh.focusID {
            await MainActor.run { AppModel.shared.showWhatNow = true }
            return
        }
        let date = info["date"] as? String ?? ""
        let dow = info["dow"] as? Int ?? 0
        let blockID = info["blockID"] as? String
        let items = (info["items"] as? String).flatMap { try? JSONDecoder().decode([Item].self, from: Data($0.utf8)) } ?? []

        switch response.actionIdentifier {
        case Self.doneAction:
            await AppModel.shared.tickPending(date: date, dow: dow, items: items)
        case Self.snoozeAction:
            let content = response.notification.request.content.mutableCopy() as! UNMutableNotificationContent
            try? await center.add(UNNotificationRequest(identifier: "\(BackgroundRefresh.snoozePrefix)\(UUID().uuidString)", content: content,
                                                        trigger: UNTimeIntervalNotificationTrigger(timeInterval: 600, repeats: false)))
        default:
            await MainActor.run { AppModel.shared.deepLink = DeepLink(date: date, blockID: blockID) }
        }
    }
}
