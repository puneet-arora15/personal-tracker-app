import Foundation

public struct SleepSettings: Codable, Equatable, Sendable {
    public var alarm = false
    public var alarmLead = 0           // minutes before the first block
    public var windDown = true
    public var windDownLead = 30       // minutes before bedtime
    public var goalMinutes = 7 * 60    // bedtime moves earlier to leave this much sleep

    public init() {}
}

/// When to wake up and go to bed, worked out from the schedule.
public enum SleepPlan {
    /// The server puts this tag on the Sleep block when the user sets a bedtime.
    static let chosenTag = "bedtime"

    /// When to get up: the day's first block, less the lead. Nil when nothing starts before noon.
    public static func wake(_ plan: DayPlan, settings: SleepSettings) -> Date? {
        guard let first = plan.blocks.first(where: \.isScheduled), first.start.minutes < 12 * 60 else { return nil }
        return DateKey.instant(plan.date, minutes: max(0, first.start.minutes - settings.alarmLead), calendar: plan.calendar)
    }

    /// The night at the end of [plan]'s day: the bedtime in the Sleep block's label, or earlier when the next
    /// day starts too soon to leave the sleep goal. A bedtime the user chose is kept as it is. Nil when the day has no closing Sleep block.
    public static func bedtime(_ plan: DayPlan, wake: Date?, settings: SleepSettings) -> Date? {
        guard let sleep = plan.blocks.last(where: \.isMidnightClose) else { return nil }
        // The block itself starts at 24:00; the real bedtime ("11:30 PM–6:30 AM") is only in its label.
        // Before 6 AM it means after midnight, at the end of this same day: "1:00–9:00 AM".
        let label = TimeOfDay.parseLabel(sleep.label)?.start.minutes ?? 0
        let usual = DateKey.instant(plan.date, minutes: label < 6 * 60 ? 1440 + label : label >= 18 * 60 ? label : 1440, calendar: plan.calendar)
        guard let wake, !sleep.tags.contains(where: { $0.t == chosenTag }) else { return usual }
        return min(usual, wake.addingTimeInterval(-Double(settings.goalMinutes) * 60))
    }
}

/// An alarm iOS is holding for the app.
public struct ScheduledAlarm: Equatable, Sendable {
    public var id: UUID
    public var fire: Date
    public init(id: UUID, fire: Date) { self.id = id; self.fire = fire }
}

public struct WakeAlarmChanges: Equatable, Sendable {
    public var add: [Date] = []
    public var cancel: [UUID] = []
}

/// Keeps the alarms iOS holds in step with the schedule.
public enum WakeAlarmPlanner {
    /// Days after today that get an alarm, so mornings are covered when the app isn't opened for a while.
    public static let daysAhead = 7
    /// Days after today the app normally loads. When one of these is missing, the server could not be reached.
    static let loadedAhead = 2

    /// `plans` are the days whose schedule is known. An unknown day keeps its alarm if the app should have been
    /// able to load it; days further out get the usual (median) wake-up time until they are loaded.
    public static func changes(existing: [ScheduledAlarm], plans: [DayPlan], today: String, now: Date,
                               settings: SleepSettings, calendar: Calendar) -> WakeAlarmChanges {
        let upcoming = existing.filter { $0.fire > now }   // one that is ringing is left alone
        guard settings.alarm else { return WakeAlarmChanges(cancel: upcoming.map(\.id)) }

        let known = Dictionary(plans.map { ($0.date, $0) }, uniquingKeysWith: { _, new in new })
        let usual = usualWake(plans, settings: settings)
        var wanted: [Date] = []
        for offset in 0...daysAhead {
            let day = DateKey.adding(days: offset, to: today, calendar: calendar)
            if let plan = known[day] {
                if let wake = SleepPlan.wake(plan, settings: settings) { wanted.append(wake) }
                continue
            }
            let held = upcoming.map(\.fire).filter { DateKey.string(from: $0, calendar: calendar) == day }
            if !held.isEmpty, offset <= loadedAhead || usual == nil {
                wanted += held
            } else if let usual {
                wanted.append(DateKey.instant(day, minutes: usual, calendar: calendar))
            }
        }

        var out = WakeAlarmChanges()
        var unmatched = wanted.filter { $0 > now }
        for alarm in upcoming {
            if let i = unmatched.firstIndex(where: { abs($0.timeIntervalSince(alarm.fire)) < 1 }) { unmatched.remove(at: i) } else { out.cancel.append(alarm.id) }
        }
        out.add = unmatched
        return out
    }

    /// The middle wake-up time of the known days, so one very early start doesn't spread to other days.
    private static func usualWake(_ plans: [DayPlan], settings: SleepSettings) -> Int? {
        let times = plans.compactMap { plan in
            SleepPlan.wake(plan, settings: settings).map { TimeOfDay(date: $0, calendar: plan.calendar).minutes }
        }.sorted()
        return times.isEmpty ? nil : times[times.count / 2]
    }
}
