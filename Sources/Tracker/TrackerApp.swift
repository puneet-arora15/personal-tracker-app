import SwiftUI
import TrackerCore

@main
struct TrackerApp: App {
    @State private var model = AppModel.shared
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
                .task { await model.start() }
                .onChange(of: phase) { _, new in
                    if new == .active { Task { await model.didBecomeActive() } }
                    if new == .background {
                        model.didLeaveScreen()
                        BackgroundRefreshService.schedule()
                    }
                }
        }
        .backgroundTask(.appRefresh(BackgroundRefresh.identifier)) {
            BackgroundRefreshService.schedule()   // the next one, before this run can be cut off
            await AppModel.shared.backgroundRefresh()
        }
    }
}
