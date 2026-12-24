import Foundation

/// A time on the schedule clock, in minutes after midnight. `24:00` is allowed (end of day).
public struct TimeOfDay: Hashable, Comparable, Sendable, Codable {
    public let minutes: Int

    public init(minutes: Int) { self.minutes = max(0, min(1440, minutes)) }

    /// Accepts "6:30", "06:30", "13:00" and "24:00".
    public init?(_ string: String) {
        let parts = string.split(separator: ":")
        guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]),
              (0...24).contains(h), (0..<60).contains(m), !(h == 24 && m != 0) else { return nil }
        self.minutes = h * 60 + m
    }

    public init(from decoder: Decoder) throws {
        let s = try decoder.singleValueContainer().decode(String.self)
        guard let t = TimeOfDay(s) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Bad time \(s)"))
        }
        self = t
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(hhmm)
    }

    public var hour: Int { minutes / 60 }
    public var minute: Int { minutes % 60 }

    /// "06:30" — the form this app sends to the server.
    public var hhmm: String { String(format: "%02d:%02d", hour, minute) }

    public var isAM: Bool { hour % 24 < 12 }
    var hour12: Int { hour % 12 == 0 ? 12 : hour % 12 }

    /// "6:30 AM"
    public var display: String { String(format: "%d:%02d %@", hour12, minute, isAM ? "AM" : "PM") }

    public static func < (a: TimeOfDay, b: TimeOfDay) -> Bool { a.minutes < b.minutes }

    /// Reads a label like "8:50–9:50 AM" or "10:00 AM–12:00 PM" back into its start and end.
    /// The label is where the current server keeps a block's end time.
    public static func parseLabel(_ label: String) -> (start: TimeOfDay, end: TimeOfDay)? {
        let parts = label.split(separator: "–", omittingEmptySubsequences: true).map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 2 else { return nil }
        func split(_ s: String) -> (h: Int, m: Int, pm: Bool?)? {
            let w = s.split(separator: " ").map(String.init)
            guard let clock = w.first else { return nil }
            let hm = clock.split(separator: ":").compactMap { Int($0) }
            guard hm.count == 2, (1...12).contains(hm[0]), (0..<60).contains(hm[1]) else { return nil }
            let mer = w.count > 1 ? w[1].uppercased() : nil
            return (hm[0], hm[1], mer == "PM" ? true : mer == "AM" ? false : nil)
        }
        guard let a = split(parts[0]), let b = split(parts[1]), let endPM = b.pm else { return nil }
        func minutes(_ h: Int, _ m: Int, pm: Bool) -> Int { (h % 12 + (pm ? 12 : 0)) * 60 + m }
        let s = minutes(a.h, a.m, pm: a.pm ?? endPM)
        var e = minutes(b.h, b.m, pm: endPM)
        if e == 0 && s > 0 { e = 1440 }       // "…–12:00 AM" means midnight at the end of the day
        return (TimeOfDay(minutes: s), TimeOfDay(minutes: e))
    }

    /// Label in the style the server's template uses: "6:30–6:50 AM", "10:00 AM–12:00 PM".
    public static func label(from start: TimeOfDay, to end: TimeOfDay) -> String {
        func clock(_ t: TimeOfDay) -> String { String(format: "%d:%02d", t.hour12, t.minute) }
        let m1 = start.isAM ? "AM" : "PM", m2 = end.isAM ? "AM" : "PM"
        if m1 == m2 { return "\(clock(start))–\(clock(end)) \(m2)" }
        return "\(clock(start)) \(m1)–\(clock(end)) \(m2)"
    }
}
