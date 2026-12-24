import ActivityKit
import SwiftUI
import TrackerCore
import WidgetKit

@main
struct TrackerWidgets: WidgetBundle {
    var body: some Widget { TrackerLiveActivity() }
}

/// The Dynamic Island and Lock Screen presentation of what's on now.
struct TrackerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TrackerActivityAttributes.self) { context in
            LockScreenView(state: context.state, stale: context.isStale)
                .activityBackgroundTint(Color.black.opacity(0.88))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let s = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(s.isResting ? "⏱" : s.emoji).font(.system(size: 32))
                }
                DynamicIslandExpandedRegion(.trailing) {
                    CountdownText(state: s).font(.system(size: 26, weight: .bold, design: .rounded)).foregroundStyle(accent)
                        .multilineTextAlignment(.trailing)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 2) {
                        Text(s.isResting ? "Rest · \(s.restLabel ?? "")" : s.title).font(.headline).lineLimit(1)
                        Text(s.upcoming ? "Starts soon" : (s.isResting ? "Next set when the timer ends" : "On now")).font(.caption2).foregroundStyle(.secondary)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 8) {
                        ProgressBar(state: s)
                        HStack {
                            if let next = s.nextTitle { Text("Next: \(s.nextEmoji ?? "") \(next)").lineLimit(1) }
                            Spacer()
                            Text("\(s.done)/\(s.total) · 💧\(String(format: "%.1f", Double(s.waterMl) / 1000))L").monospacedDigit()
                        }
                        .font(.caption).foregroundStyle(.secondary)
                    }
                }
            } compactLeading: {
                Text(s.isResting ? "⏱" : s.emoji)
            } compactTrailing: {
                CountdownText(state: s).frame(maxWidth: 54).monospacedDigit().foregroundStyle(accent)
            } minimal: {
                Text(s.isResting ? "⏱" : s.emoji)
            }
        }
    }
}

private let accent = Color(red: 0.91, green: 1.0, blue: 0.28)

/// Counts down to the end of the block (or to its start when it hasn't begun, or to the end of a rest).
/// The range must always run forwards, so each end is clamped to just after now.
struct CountdownText: View {
    let state: LiveActivityState
    var body: some View {
        let now = Date()
        let target = state.restEnd ?? state.validUntil
        Text(timerInterval: now...max(target, now.addingTimeInterval(1)), countsDown: true, showsHours: false)
    }
}

struct ProgressBar: View {
    let state: LiveActivityState
    var body: some View {
        let now = Date()
        if let rest = state.restEnd {
            ProgressView(timerInterval: now...max(rest, now.addingTimeInterval(1)), countsDown: true, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                .tint(accent)
        } else if state.upcoming {
            ProgressView(value: 0).tint(accent)
        } else {
            ProgressView(timerInterval: state.start...max(state.end, state.start.addingTimeInterval(1)), countsDown: false, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                .tint(accent)
        }
    }
}

struct LockScreenView: View {
    let state: LiveActivityState
    let stale: Bool

    var body: some View {
        HStack(spacing: 14) {
            Text(state.isResting ? "⏱" : state.emoji).font(.system(size: 40))
            VStack(alignment: .leading, spacing: 6) {
                Text(state.isResting ? "Rest · \(state.restLabel ?? "")" : state.title).font(.headline).lineLimit(1)
                if stale {
                    Text("Open Tracker to refresh").font(.caption).foregroundStyle(.secondary)
                } else {
                    ProgressBar(state: state)
                    HStack {
                        if let n = state.nextTitle { Text("Next: \(state.nextEmoji ?? "") \(n)").lineLimit(1) }
                        Spacer()
                        Text("\(state.done)/\(state.total)").monospacedDigit()
                    }.font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            if !stale {
                VStack(alignment: .trailing, spacing: 0) {
                    CountdownText(state: state).font(.system(size: 30, weight: .bold, design: .rounded)).foregroundStyle(accent).multilineTextAlignment(.trailing)
                    Text(state.isResting ? "rest" : (state.upcoming ? "to start" : "left")).font(.caption2).foregroundStyle(.secondary)
                }.frame(maxWidth: 110)
            }
        }
        .padding(16)
    }
}
