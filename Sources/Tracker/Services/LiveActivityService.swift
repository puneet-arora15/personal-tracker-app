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
            lastError = Self.describe(error)   // e.g. requested while the app is in the background
        }
    }

    /// ActivityKit's localizedDescription is usually just "operation couldn't be completed"; the case name is what matters.
    static func describe(_ error: Error) -> String {
        let ns = error as NSError
        return "\(error) [\(ns.domain) code \(ns.code)]"
    }

    /// Checks everything a Live Activity needs and tries to start a real 30 s one. Returns a report to read or copy.
    func diagnose() async -> String {
        var out: [String] = []
        let info = Bundle.main.infoDictionary
        out.append("Bundle id: \(Bundle.main.bundleIdentifier ?? "?")")
        out.append("1. Info.plist NSSupportsLiveActivities: \(info?["NSSupportsLiveActivities"].map { "\($0)" } ?? "MISSING  ← the app was built without it")")
        if let plugins = Bundle.main.builtInPlugInsURL, let items = try? FileManager.default.contentsOfDirectory(atPath: plugins.path) {
            out.append("2. Embedded extensions: \(items.isEmpty ? "NONE" : items.joined(separator: ", "))")
        } else {
            out.append("2. Embedded extensions: NONE  ← the widget extension is not in the app")
        }
        let auth = ActivityAuthorizationInfo()
        out.append("3. iOS allows Live Activities for this app: \(auth.areActivitiesEnabled)")
        out.append("   (if false: iOS Settings → Tracker → Live Activities)")
        out.append("4. Activities already running: \(Activity<TrackerActivityAttributes>.activities.count)")

        let now = Date()
        let state = LiveActivityPlanner.rest(label: "Diagnostics", until: now.addingTimeInterval(30), now: now)
        do {
            let a = try Activity.request(attributes: TrackerActivityAttributes(dayLabel: "Diagnostics"),
                                         content: ActivityContent(state: state, staleDate: now.addingTimeInterval(30)), pushType: nil)
            activity = a
            last = state
            out.append("5. Start a 30 s test activity: OK (id \(a.id), state \(a.activityState))")
            out.append("   → leave the app now (Home gesture / lock). A 30 s countdown should show in the island.")
            out.append("   → if it is not there but this says OK, the extension is installed but iOS can't draw it.")
        } catch {
            out.append("5. Start a 30 s test activity: FAILED — \(Self.describe(error))")
        }
        if let e = lastError { out.append("Last error: \(e)") }
        return out.joined(separator: "\n")
    }

    func end() async {
        for a in Activity<TrackerActivityAttributes>.activities { await a.end(nil, dismissalPolicy: .immediate) }
        activity = nil
        last = nil
    }
}
