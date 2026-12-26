import Foundation

/// A stretch of the day with nothing planned. It is worked out from the blocks and never saved, so it can't be in
/// the way of a change, and it disappears by itself when something fills it.
public struct FreeSlot: Hashable, Identifiable, Sendable {
    /// Shorter gaps are room to breathe between blocks. The server uses the same number (`MIN_FREE` in free-time.js).
    public static let minimum = 20

    public var date: String
    public var start: TimeOfDay
    public var end: TimeOfDay

    public init(date: String, start: TimeOfDay, end: TimeOfDay) { self.date = date; self.start = start; self.end = end }

    public var id: String { "\(date)|\(start.minutes)" }
    public var minutes: Int { end.minutes - start.minutes }

    /// "45 min", "2 h" or "3 h 30 min"
    public var length: String {
        let (h, m) = (minutes / 60, minutes % 60)
        return [h > 0 ? "\(h) h" : nil, m > 0 ? "\(m) min" : nil].compactMap { $0 }.joined(separator: " ")
    }

    /// "2:30–6:00 PM" or "10:00 AM–12:00 PM", like a block's label.
    public var label: String {
        let from = start.isAM == end.isAM ? String(start.display.dropLast(3)) : start.display
        return "\(from)–\(end.display)"
    }

    /// What is left of it at [now], from the next five minutes on. Nil when it is as good as over.
    public func remaining(at now: Date, calendar: Calendar = .current) -> FreeSlot? {
        let today = DateKey.string(from: now, calendar: calendar)
        if date != today { return date > today ? self : nil }
        let next = (TimeOfDay(date: now, calendar: calendar).minutes + 4) / 5 * 5
        let left = FreeSlot(date: date, start: TimeOfDay(minutes: max(start.minutes, next)), end: end)
        return left.minutes >= 5 ? left : nil
    }
}

/// One row of a day's list.
public enum DayEntry: Identifiable, Sendable {
    case block(Segment)
    case free(FreeSlot)

    public var id: String {
        switch self {
        case .block(let s): return "block-\(s.id)"
        case .free(let f): return "free-\(f.id)"
        }
    }
}

extension DayPlan {
    /// The day's blocks without the opening Sleep, with free time in between and from the last block to bedtime.
    public var entries: [DayEntry] {
        let ends = ScheduleMath.endMinutes(blocks)
        let bed = SleepPlan.bedtime(self, wake: nil, settings: SleepSettings()).map { bedtime in
            bedtime >= DateKey.instant(date, minutes: 1440, calendar: calendar) ? 1440 : TimeOfDay(date: bedtime, calendar: calendar).minutes
        } ?? 1440
        var out: [DayEntry] = []
        var freeFrom: Int?
        func free(until end: Int) {
            guard let start = freeFrom, end - start >= FreeSlot.minimum else { return }
            out.append(.free(FreeSlot(date: date, start: TimeOfDay(minutes: start), end: TimeOfDay(minutes: end))))
        }
        for (i, s) in segments.enumerated() where !s.block.isBookend {
            if s.block.isScheduled {
                free(until: s.block.start.minutes)
                freeFrom = ends[i]
            } else {
                free(until: bed)
                freeFrom = nil
            }
            out.append(.block(s))
        }
        free(until: bed)
        return out
    }

    public var freeSlots: [FreeSlot] {
        entries.compactMap { if case .free(let f) = $0 { return f } else { return nil } }
    }
}

/// Which tasks could go into free time, and for how long.
public enum FreeTime {
    /// For a task without estimates.
    public static let defaultMinutes = 30

    /// How long to plan for the task in [slot]: its unfinished steps together, or as much of them as fits.
    /// Nil when not even the next step fits.
    public static func minutes(for todo: Todo, in slot: FreeSlot) -> Int? {
        let next = todo.nextStep?.minutes ?? min(defaultMinutes, slot.minutes)
        guard slot.minutes > 0, next <= slot.minutes else { return nil }
        let known = todo.steps.filter { !$0.done }.compactMap(\.minutes).reduce(0, +)
        return min(known > 0 ? known : defaultMinutes, slot.minutes)
    }

    /// The open tasks that fit, most urgent first. A task that already has a block that day is left out.
    public static func tasks(_ todos: [Todo], sections: [TodoSection], blocks: [Block], today: String, slot: FreeSlot,
                             calendar: Calendar = .current) -> [Todo] {
        let planned = Set(blocks.map(\.title))
        return WhatNow.ranked(todos, sections: sections, today: today, freeMinutes: slot.minutes, calendar: calendar)
            .filter { !planned.contains($0.title) && minutes(for: $0, in: slot) != nil }
    }

    /// Sets time aside for the task at the start of [slot]. Nil when it doesn't fit.
    public static func op(for todo: Todo, in slot: FreeSlot) -> PlanOp? {
        minutes(for: todo, in: slot).map {
            PlanOp(.addBlock, date: slot.date, time: slot.start.hhmm, endTime: TimeOfDay(minutes: slot.start.minutes + $0).hhmm, title: todo.title, emoji: "📌")
        }
    }
}
