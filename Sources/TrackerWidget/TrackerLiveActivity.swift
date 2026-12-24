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
            // "stale" only matters once the block is over and no rest is running; a stale date set at the end
            // of a rest must flip the view back to the block, not to "Open Tracker to refresh".
            LockScreenView(state: context.state, stale: context.isStale && context.state.isExpired(at: Date()))
                .activityBackgroundTint(Color.black.opacity(0.88))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let s = context.state
            let resting = s.isResting(at: Date())
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(resting ? "⏱" : s.emoji).font(.system(size: 32))
                }
                DynamicIslandExpandedRegion(.trailing) {
                    CountdownText(state: s).font(.system(size: 26, weight: .bold, design: .rounded)).foregroundStyle(accent)
                        .frame(width: 96, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 2) {
                        Text(resting ? "Rest · \(s.restLabel ?? "")" : s.title).font(.headline).lineLimit(1)
                        Text(s.upcoming ? "Starts soon" : (resting ? "Next set when the timer ends" : "On now")).font(.caption2).foregroundStyle(.secondary)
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
                Text(resting ? "⏱" : s.emoji)
            } compactTrailing: {
                // A timer Text fills whatever width it is offered, and the compact slot offers none unless told:
                // without a fixed width it collapses and nothing is drawn.
                CountdownText(state: s)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .frame(width: 48, alignment: .trailing)
                    .foregroundStyle(accent)
            } minimal: {
                Text(resting ? "⏱" : s.emoji)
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
        let target = state.isResting(at: now) ? (state.restEnd ?? state.validUntil) : state.validUntil
        Text(timerInterval: now...max(target, now.addingTimeInterval(1)), countsDown: true, showsHours: false)
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }
}

struct ProgressBar: View {
    let state: LiveActivityState
    var body: some View {
        let now = Date()
        if state.isResting(at: now), let rest = state.restEnd {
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
            Text(state.isResting(at: Date()) ? "⏱" : state.emoji).font(.system(size: 40))
            VStack(alignment: .leading, spacing: 6) {
                Text(state.isResting(at: Date()) ? "Rest · \(state.restLabel ?? "")" : state.title).font(.headline).lineLimit(1)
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
                    CountdownText(state: state).font(.system(size: 30, weight: .bold, design: .rounded)).foregroundStyle(accent)
                        .frame(width: 110, alignment: .trailing)
                    Text(state.isResting(at: Date()) ? "rest" : (state.upcoming ? "to start" : "left")).font(.caption2).foregroundStyle(.secondary)
                }.frame(maxWidth: 110)
            }
        }
        .padding(16)
    }
}
