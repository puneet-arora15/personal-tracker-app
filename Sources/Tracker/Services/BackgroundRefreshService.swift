import BackgroundTasks
import Foundation
import TrackerCore

/// Asks iOS to wake the app now and then, so notifications stay planned without it being opened.
/// iOS decides when (or whether) that happens, so the last run is recorded for Settings to show.
enum BackgroundRefreshService {
    private static let lastRunKey = "lastBackgroundRefresh"

    static var lastRun: Date? { UserDefaults.standard.object(forKey: lastRunKey) as? Date }
    static func recordRun() { UserDefaults.standard.set(Date(), forKey: lastRunKey) }

    /// Replaces any request already waiting.
    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: BackgroundRefresh.identifier)
        request.earliestBeginDate = BackgroundRefresh.earliestBegin(now: Date())
        try? BGTaskScheduler.shared.submit(request)
    }
}
