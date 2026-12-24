import ActivityKit
import Foundation
import TrackerCore

/// Owns the Dynamic Island / Lock Screen activity. An activity can only be *started* while the app is in
/// the foreground, and can only be updated while the app is running, so the app refreshes it whenever it
/// gets the chance (opening, ticking, a gym rest timer, a notification action). See README.
@MainActor
final class LiveActivityService {
    static let shared = LiveActivityService()
    private var activity: Activity<TrackerActivityAttributes>?
    private var last: LiveActivityState?
    private(set) var lastError: String?

    var isAvailable: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }
    var isRunning: Bool { activity != nil || !Activity<TrackerActivityAttributes>.activities.isEmpty }
    var lastSummary: String { last.map { $0.isResting ? "rest · \($0.restLabel ?? "")" : $0.title } ?? "none" }

    /// Shows [state], or ends the activity when it is nil.
    func sync(_ state: LiveActivityState?, dayLabel: String) async {
        guard isAvailable else { return }
        if activity == nil { activity = Activity<TrackerActivityAttributes>.activities.first }
        guard let state else { await end(); return }
        if state == last, activity != nil { return }

        let content = ActivityContent(state: state, staleDate: state.staleDate(now: Date()))
        if let activity, activity.activityState == .active || activity.activityState == .stale {
            await activity.update(content)
            last = state
            return
        }
        do {
            activity = try Activity.request(attributes: TrackerActivityAttributes(dayLabel: dayLabel), content: content, pushType: nil)
            last = state
            lastError = nil
        } catch {
            lastError = error.localizedDescription   // e.g. requested while the app is in the background
        }
    }

    func end() async {
        for a in Activity<TrackerActivityAttributes>.activities { await a.end(nil, dismissalPolicy: .immediate) }
        activity = nil
        last = nil
    }
}
