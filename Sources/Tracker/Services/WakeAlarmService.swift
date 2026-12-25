import Foundation
import SwiftUI
import TrackerCore
#if canImport(AlarmKit)
import ActivityKit
import AlarmKit
#endif

/// Holds the wake-up alarms in AlarmKit, which rings through silent mode and Focus. Needs iOS 26.
/// There is no snooze: AlarmKit shows a snooze as a countdown in the Dynamic Island, which is only for gym rests.
@MainActor
final class WakeAlarmService {
    static let shared = WakeAlarmService()

    struct State {
        var next: Date?
        var problem: String?
    }

    static var isSupported: Bool {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) { return true }
        #endif
        return false
    }

    private static let unsupported = "The wake-up alarm needs iOS 26 or later."
    private static let refused = "Allow alarms for Tracker in iOS Settings, then try again."

    private var running: Task<State, Never>?
    private var testID: UUID?   // a routine sync must not cancel the test alarm

    /// Returns why alarms can't be set, or nil when they can. iOS asks once.
    func requestPermission() async -> String? {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            do { return try await AlarmManager.shared.requestAuthorization() == .authorized ? nil : Self.refused }
            catch { return "iOS did not allow alarms: \(error)" }
        }
        #endif
        return Self.unsupported
    }

    /// Makes the changes the planner asks for. One at a time: two at once would both add the same alarm.
    func sync(_ changes: @escaping ([ScheduledAlarm]) -> WakeAlarmChanges) async -> State {
        let previous = running
        let task = Task { () -> State in
            _ = await previous?.value
            return await self.apply(changes)
        }
        running = task
        return await task.value
    }

    /// Rings in ten seconds. Returns what went wrong, if anything.
    func scheduleTest() async -> String? {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            if let refusal = await requestPermission() { return refusal }
            let id = UUID()
            testID = id
            do { try await add(id: id, at: Date().addingTimeInterval(10), title: "Test alarm"); return nil }
            catch { return "\(error)" }
        }
        #endif
        return Self.unsupported
    }

    private func apply(_ changes: ([ScheduledAlarm]) -> WakeAlarmChanges) async -> State {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            guard AlarmManager.shared.authorizationState == .authorized else { return State(problem: Self.refused) }
            do {
                let wanted = changes(try held())
                // New ones first: being cut off half-way must not leave a morning without an alarm.
                for fire in wanted.add { try await add(id: UUID(), at: fire, title: "Wake up") }
                for id in wanted.cancel { try AlarmManager.shared.cancel(id: id) }
                return State(next: try held().map(\.fire).filter { $0 > Date() }.min())
            } catch {
                return State(next: (try? held())?.map(\.fire).filter { $0 > Date() }.min(), problem: "iOS did not set every alarm: \(error)")
            }
        }
        #endif
        return State(problem: Self.unsupported)
    }

    #if canImport(AlarmKit)
    @available(iOS 26.0, *)
    private func held() throws -> [ScheduledAlarm] {
        try AlarmManager.shared.alarms.compactMap { alarm in
            guard alarm.id != testID, case .fixed(let fire)? = alarm.schedule else { return nil }
            return ScheduledAlarm(id: alarm.id, fire: fire)
        }
    }

    @available(iOS 26.0, *)
    private func add(id: UUID, at fire: Date, title: LocalizedStringResource) async throws {
        // The initialiser without a stop button needs iOS 26.1, so this uses the older one.
        let alert = AlarmPresentation.Alert(title: title, stopButton: AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.fill"))
        let attributes = AlarmAttributes<WakeAlarmMetadata>(presentation: AlarmPresentation(alert: alert), metadata: WakeAlarmMetadata(), tintColor: Theme.accent)
        _ = try await AlarmManager.shared.schedule(id: id, configuration: AlarmManager.AlarmConfiguration(schedule: .fixed(fire), attributes: attributes, sound: .default))
    }
    #endif
}

#if canImport(AlarmKit)
/// AlarmKit requires a type here; the alarm needs no extra data.
@available(iOS 26.0, *)
struct WakeAlarmMetadata: AlarmMetadata {}
#endif
