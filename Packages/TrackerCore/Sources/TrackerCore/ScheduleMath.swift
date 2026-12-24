import Foundation

/// The rules for ordering a day's blocks and working out where each one ends.
public enum ScheduleMath {
    /// Sorted by start time; equal starts keep their given order.
    public static func sorted(_ blocks: [Block]) -> [Block] {
        blocks.enumerated().sorted { a, b in
            a.element.start == b.element.start ? a.offset < b.offset : a.element.start < b.element.start
        }.map(\.element)
    }

    /// End of each block (minutes after midnight) for blocks already sorted by start. In order of preference:
    /// its own `endTime`, the end written in its label (how today's server stores it — and blocks can end before
    /// the next one starts), then the next block's start. Never later than the next block's start.
    public static func endMinutes(_ sorted: [Block]) -> [Int] {
        sorted.enumerated().map { i, b in
            let start = b.start.minutes
            let nextStart = i + 1 < sorted.count ? sorted[i + 1].start.minutes : 1440
            let cap = max(nextStart, start)
            var end: Int?
            if let e = b.explicitEnd?.minutes, e > start {
                end = e
            } else if !b.isBookend, let p = TimeOfDay.parseLabel(b.label), p.start.minutes == start, p.end.minutes > start {
                end = p.end.minutes
            }
            return min(end ?? cap, cap)
        }
    }
}
