import Foundation

/// A block placed on the clock: when it starts and when it ends on a given day.
public struct Segment: Hashable, Identifiable, Sendable {
    public var block: Block
    public var start: Date
    public var end: Date
    public var id: String { block.id }
    public var duration: TimeInterval { end.timeIntervalSince(start) }
    /// A long stretch such as Work. These are always notified, even with nothing left to tick.
    public var isBig: Bool { duration >= 2 * 3600 }
    public func contains(_ date: Date) -> Bool { date >= start && date < end }
}

/// One day's blocks, sorted by start time, with each block's end worked out.
/// A block ends at its `endTime` if it has one, otherwise when the next block starts.
public struct DayPlan: Sendable {
    public let date: String
    public let calendar: Calendar
    public let segments: [Segment]

    public init(date: String, blocks: [Block], calendar: Calendar = .current) {
        self.date = date
        self.calendar = calendar
        func at(_ t: TimeOfDay) -> Date { DateKey.instant(date, minutes: t.minutes, calendar: calendar) }

        let sorted = ScheduleMath.sorted(blocks)
        let ends = ScheduleMath.endMinutes(sorted)

        var out: [Segment] = []
        for (i, b) in sorted.enumerated() {
            out.append(Segment(block: b, start: at(b.start), end: at(TimeOfDay(minutes: ends[i]))))
        }
        segments = out
    }

    public var blocks: [Block] { segments.map(\.block) }

    /// The segment running at [date]. Bookends (sleep) are skipped unless asked for.
    public func current(at date: Date, includeBookends: Bool = false) -> Segment? {
        segments.last { $0.contains(date) && (includeBookends || $0.block.isScheduled) }
    }

    /// The first real (scheduled, non-bookend) segment that starts after [date].
    public func next(after date: Date) -> Segment? {
        segments.first { $0.start > date && $0.block.isScheduled }
    }

    public func segment(forBlockID id: String) -> Segment? { segments.first { $0.id == id } }
}
