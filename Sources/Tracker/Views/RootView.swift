import SwiftUI
import TrackerCore

struct RootView: View {
    @Environment(AppModel.self) private var model
    @State private var tab = Tab.today

    enum Tab: Hashable { case today, plan, tasks, insights, more }

    var body: some View {
        Group {
            if model.configured {
                TabView(selection: $tab) {
                    TodayView().tabItem { Label("Today", systemImage: "sun.max.fill") }.tag(Tab.today)
                    PlanChatView().tabItem { Label("Plan", systemImage: "sparkles") }.tag(Tab.plan)
                    TasksView().tabItem { Label("Tasks", systemImage: "checklist") }.tag(Tab.tasks)
                    InsightsView().tabItem { Label("Insights", systemImage: "chart.bar.fill") }.tag(Tab.insights)
                    MoreView().tabItem { Label("More", systemImage: "ellipsis.circle") }.tag(Tab.more)
                }
            } else {
                SignInView()
            }
        }
        .onChange(of: model.deepLink) { _, link in
            if link != nil { tab = .today }
        }
        .onChange(of: model.showWhatNow) { _, show in
            if show { tab = .today }
        }
        .onChange(of: model.planRequest) { _, request in
            if request != nil { tab = .plan }
        }
    }
}
