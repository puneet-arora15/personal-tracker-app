import Foundation

/// What the Dynamic Island / Lock Screen shows. Plain data so it can be computed and tested anywhere.
public struct LiveActivityState: Codable, Hashable, Sendable {
    public var title: String
    public var emoji: String
    public var start: Date
    public var end: Date
    public var upcoming: Bool          // true: the block hasn't started yet, count down to `start`
    public var nextTitle: String?
    public var nextEmoji: String?
    public var nextStart: Date?
    public var done: Int
    public var total: Int
    public var waterMl: Int
    public var restEnd: Date?          // set while a gym rest timer is running
    public var restLabel: String?

    public init(title: String, emoji: String, start: Date, end: Date, upcoming: Bool = false, nextTitle: String? = nil,
                nextEmoji: String? = nil, nextStart: Date? = nil, done: Int = 0, total: Int = 0, waterMl: Int = 0,
                restEnd: Date? = nil, restLabel: String? = nil) {
        self.title = title; self.emoji = emoji; self.start = start; self.end = end; self.upcoming = upcoming
        self.nextTitle = nextTitle; self.nextEmoji = nextEmoji; self.nextStart = nextStart
        self.done = done; self.total = total; self.waterMl = waterMl; self.restEnd = restEnd; self.restLabel = restLabel
    }

    /// The moment this state stops being accurate and the activity should be refreshed.
    public var validUntil: Date { upcoming ? start : end }
    public var isResting: Bool { restEnd != nil }
}

public enum LiveActivityPlanner {
    /// State for [now], or nil when there is nothing to show (asleep, or the day is over).
    public static func state(plan: DayPlan, progress: DayProgress, now: Date) -> LiveActivityState? {
        // Asleep (inside a bookend): nothing to show.
        if let sleeping = plan.current(at: now, includeBookends: true), !sleeping.block.isScheduled { return nil }
        let current = plan.current(at: now)
        let next = plan.next(after: now)

        func make(_ seg: Segment, upcoming: Bool, after: Segment?) -> LiveActivityState {
            LiveActivityState(title: seg.block.title, emoji: seg.block.emoji, start: seg.start, end: seg.end, upcoming: upcoming,
                              nextTitle: after?.block.title, nextEmoji: after?.block.emoji, nextStart: after?.start,
                              done: progress.done, total: progress.total, waterMl: progress.waterMl)
        }

        if let current {
            // "Up next" is the following real block, even if a bookend sits between.
            return make(current, upcoming: false, after: plan.next(after: current.start))
        }
        // Between blocks (a gap, or before the day's first block): count down to the next one.
        if let next { return make(next, upcoming: true, after: plan.next(after: next.start)) }
        return nil
    }

    /// When the state computed at [now] goes stale.
    public static func nextChange(plan: DayPlan, now: Date) -> Date? {
        state(plan: plan, progress: DayProgress(), now: now)?.validUntil
    }
}

#if canImport(ActivityKit)
import ActivityKit

public struct TrackerActivityAttributes: ActivityAttributes {
    public typealias ContentState = LiveActivityState
    public var dayLabel: String
    public init(dayLabel: String) { self.dayLabel = dayLabel }
}
#endif
