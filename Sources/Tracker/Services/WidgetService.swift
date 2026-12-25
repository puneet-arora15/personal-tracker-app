import Foundation
import TrackerCore
import WidgetKit

/// Hands the schedule to the Lock Screen widget and knows whether that widget is in use.
enum WidgetService {
    enum Status { case notShared, notAdded, waiting, working }

    static func publish(today: String, days: [String: [Block]]) {
        guard let store = WidgetStore.shared,
              let schedule = WidgetSchedule.current(today: today, loaded: days, previous: store.read()) else { return }
        if store.write(schedule) { reload() }
    }

    static func clear() {
        WidgetStore.shared?.clear()
        reload()
    }

    static func status() async -> Status {
        guard let store = WidgetStore.shared else { return .notShared }
        let added = await withCheckedContinuation { (done: CheckedContinuation<Bool, Never>) in
            WidgetCenter.shared.getCurrentConfigurations { result in
                done.resume(returning: ((try? result.get()) ?? []).contains { $0.kind == WidgetStore.kind })
            }
        }
        guard added else { return .notAdded }
        return store.hasDrawn ? .working : .waiting
    }

    private static func reload() { WidgetCenter.shared.reloadTimelines(ofKind: WidgetStore.kind) }
}
