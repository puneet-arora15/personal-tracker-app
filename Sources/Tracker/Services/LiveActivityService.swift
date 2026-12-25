import ActivityKit
import Foundation
import TrackerCore

/// Owns the Dynamic Island / Lock Screen activity, which only ever shows the gym rest timer. An activity can
/// only be *started* while the app is in the foreground, and only ended while the app is running. See README.
@MainActor
final class LiveActivityService {
    static let shared = LiveActivityService()
    private var activity: Activity<TrackerActivityAttributes>?
    private var last: RestState?
    private var testEnd: Date?   // while the diagnostics activity runs, a routine sync must not end it
    private(set) var lastError: String?

    var isAvailable: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }
    var isRunning: Bool { activity != nil || !Activity<TrackerActivityAttributes>.activities.isEmpty }
    var lastSummary: String { last.map { "rest · \($0.label)" } ?? "none" }

    /// Activities iOS still considers ours. "Alive" means *anything except* ended/dismissed: matching only
    /// `.active`/`.stale` made any other state look dead, so the app kept starting new activities until it
    /// hit the limit of 5 (`targetMaximumExceeded`) and could start none.
    private var live: [Activity<TrackerActivityAttributes>] {
        Activity<TrackerActivityAttributes>.activities.filter { $0.activityState != .ended && $0.activityState != .dismissed }
    }

    /// Shows [state], or ends the activity when it is nil. There is only ever one activity.
    func sync(_ state: RestState?) async {
        guard isAvailable else { return }
        guard let state else {
            if let testEnd, testEnd > Date() { return }
            await end()
            return
        }

        // The system's list is the truth (it survives relaunches). Keep one, end any extras.
        let alive = live
        for extra in alive.dropFirst() { await extra.end(nil, dismissalPolicy: .immediate) }

        let content = ActivityContent(state: state, staleDate: state.end)
        if let existing = alive.first {
            activity = existing
            if state != last { await existing.update(content); last = state }
            return
        }
        await start(state, content: content, retry: true)
    }

    private func start(_ state: RestState, content: ActivityContent<RestState>, retry: Bool) async {
        do {
            activity = try Activity.request(attributes: TrackerActivityAttributes(), content: content, pushType: nil)
            last = state
            lastError = nil
        } catch {
            let text = Self.describe(error)
            // Leftovers from an earlier run filled all the slots: clear them and try once more.
            if retry, text.contains("targetMaximumExceeded") || text.contains("globalMaximumExceeded") {
                await end()
                await start(state, content: content, retry: false)
                return
            }
            lastError = text   // e.g. requested while the app is in the background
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
        if let plugins = Bundle.main.builtInPlugInsURL,
           let ext = (try? FileManager.default.contentsOfDirectory(at: plugins, includingPropertiesForKeys: nil))?.first(where: { $0.pathExtension == "appex" }),
           let bundle = Bundle(url: ext) {
            let point = (bundle.infoDictionary?["NSExtension"] as? [String: Any])?["NSExtensionPointIdentifier"]
            let exeOK = bundle.executableURL.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
            out.append("   extension id: \(bundle.bundleIdentifier ?? "?")")
            out.append("   extension point: \(point.map { "\($0)" } ?? "MISSING  ← needs com.apple.widgetkit-extension")")
            out.append("   executable present: \(exeOK)   id starts with app id: \((bundle.bundleIdentifier ?? "").hasPrefix(Bundle.main.bundleIdentifier ?? "?"))")
            // xtool bug #313: an extension linked without the workaround in Package.swift is ~49 KB and EMPTY
            // (a real one is 400 KB+). The island then shows a blank pill.
            let size = (bundle.executableURL.flatMap { try? FileManager.default.attributesOfItem(atPath: $0.path)[.size] as? Int }) ?? 0
            out.append("   executable size: \(size / 1024) KB\(size < 150_000 ? "  ← EMPTY: widget code was stripped (see xtool#313 note in Package.swift)" : "")")
        }
        let auth = ActivityAuthorizationInfo()
        out.append("3. iOS allows Live Activities for this app: \(auth.areActivitiesEnabled)")
        out.append("   (if false: iOS Settings → Tracker → Live Activities)")
        let leftovers = Activity<TrackerActivityAttributes>.activities.count
        out.append("4. Activities already running: \(leftovers)\(leftovers >= 5 ? "  ← at the limit of 5; this is what blocks new ones" : "")")
        if leftovers > 0 { await end(); out.append("   cleared \(leftovers) leftover activit\(leftovers == 1 ? "y" : "ies") so the test can start") }

        let now = Date()
        let state = RestState(label: "Diagnostics", start: now, seconds: 30)
        do {
            let a = try Activity.request(attributes: TrackerActivityAttributes(),
                                         content: ActivityContent(state: state, staleDate: state.end), pushType: nil)
            activity = a
            last = state
            testEnd = state.end
            out.append("5. Start a 30 s test activity: OK (id \(a.id), state \(a.activityState))")
            out.append("   → leave the app now (Home gesture / lock). A 30 s countdown should show in the island.")
            out.append("   → if it is not there but this says OK, the extension is installed but iOS can't draw it.")
        } catch {
            out.append("5. Start a 30 s test activity: FAILED — \(Self.describe(error))")
        }
        if let e = lastError { out.append("Last error: \(e)") }
        out.append("6. Lock Screen widget: \(await WidgetService.status())")
        out.append("   \(WidgetStore.sharingReport)")
        return out.joined(separator: "\n")
    }

    func end() async {
        for a in Activity<TrackerActivityAttributes>.activities { await a.end(nil, dismissalPolicy: .immediate) }
        activity = nil
        last = nil
        testEnd = nil
    }
}
