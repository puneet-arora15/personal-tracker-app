import ActivityKit
import SwiftUI
import TrackerCore
import WidgetKit

@main
struct TrackerWidgets: WidgetBundle {
    var body: some Widget {
        TrackerLiveActivity()
        NowNextWidget()
    }
}

/// The Dynamic Island and Lock Screen presentation of the rest between two gym sets.
struct TrackerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TrackerActivityAttributes.self) { context in
            LockScreenView(rest: context.state, over: isOver(context))
                .activityBackgroundTint(Color.black.opacity(0.88))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let rest = context.state
            let over = isOver(context)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text("⏱").font(.system(size: 32))
                }
                DynamicIslandExpandedRegion(.trailing) {
                    CountdownText(rest: rest, over: over).font(.system(size: 26, weight: .bold, design: .rounded)).foregroundStyle(accent)
                        .frame(width: 96, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 2) {
                        Text(over ? "Rest over" : "Rest · \(rest.label)").font(.headline).lineLimit(1)
                        Text(over ? "Time for your next set" : "Next set when the timer ends").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    RestBar(rest: rest, over: over)
                }
            } compactLeading: {
                Text("⏱")
            } compactTrailing: {
                // A timer Text fills whatever width it is offered, and the compact slot offers none unless told:
                // without a fixed width it collapses and nothing is drawn.
                CountdownText(rest: rest, over: over)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .frame(width: 48, alignment: .trailing)
                    .foregroundStyle(accent)
            } minimal: {
                Text("⏱")
            }
        }
    }

    /// The activity goes stale when the rest ends, which makes iOS redraw it even if the app is suspended.
    private func isOver(_ context: ActivityViewContext<TrackerActivityAttributes>) -> Bool {
        context.isStale || context.state.isOver(at: Date())
    }
}

private let accent = Color(red: 0.91, green: 1.0, blue: 0.28)

struct CountdownText: View {
    let rest: RestState
    let over: Bool
    var body: some View {
        if over {
            Text("Go")
        } else {
            Text(timerInterval: rest.start...rest.end, countsDown: true, showsHours: false)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }
}

struct RestBar: View {
    let rest: RestState
    let over: Bool
    var body: some View {
        if over {
            ProgressView(value: 0).tint(accent)
        } else {
            ProgressView(timerInterval: rest.start...rest.end, countsDown: true, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                .tint(accent)
        }
    }
}

struct LockScreenView: View {
    let rest: RestState
    let over: Bool

    var body: some View {
        HStack(spacing: 14) {
            Text("⏱").font(.system(size: 40))
            VStack(alignment: .leading, spacing: 6) {
                Text(over ? "Rest over" : "Rest · \(rest.label)").font(.headline).lineLimit(1)
                if over {
                    Text("Time for your next set").font(.caption).foregroundStyle(.secondary)
                } else {
                    RestBar(rest: rest, over: over)
                }
            }
            Spacer(minLength: 0)
            CountdownText(rest: rest, over: over).font(.system(size: 30, weight: .bold, design: .rounded)).foregroundStyle(accent)
                .frame(width: 110, alignment: .trailing)
        }
        .padding(16)
    }
}
