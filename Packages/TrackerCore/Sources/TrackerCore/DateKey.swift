import Foundation

/// 'YYYY-MM-DD' day keys, built from calendar components (no DateFormatter, no UTC surprises).
public enum DateKey {
    public static func string(from date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// 'YYYY-MM-DD HH:MM' on this phone's clock.
    static func moment(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return string(from: date, calendar: calendar) + String(format: " %02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    /// Start of that day (midnight) in [calendar]'s time zone.
    public static func date(from key: String, calendar: Calendar = .current) -> Date? {
        let p = key.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }

    /// The instant at `minutes` after midnight on day [key], by the *wall clock*. Adding raw minutes to
    /// midnight would be an hour out on the days the clocks change. 1440 is midnight at the end of the day.
    public static func instant(_ key: String, minutes: Int, calendar: Calendar = .current) -> Date {
        guard let start = date(from: key, calendar: calendar) else { return Date(timeIntervalSince1970: 0) }
        if minutes >= 1440 {
            let nextDay = calendar.date(byAdding: .day, value: 1, to: start) ?? start
            return calendar.date(byAdding: .minute, value: minutes - 1440, to: nextDay) ?? nextDay
        }
        return calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: start) ?? start
    }

    public static func isValid(_ key: String) -> Bool {
        key.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil
    }

    public static func adding(days: Int, to key: String, calendar: Calendar = .current) -> String {
        guard let d = date(from: key, calendar: calendar), let r = calendar.date(byAdding: .day, value: days, to: d) else { return key }
        return string(from: r, calendar: calendar)
    }

    /// The day to show when the app is opened. Someone who was on "today" moves on to the new day;
    /// a day they picked themselves stays.
    public static func dayToShow(selected: String, lastToday: String, today: String) -> String {
        selected == lastToday ? today : selected
    }

    /// Monday = 0 … Sunday = 6, the tracker's convention.
    public static func dow(_ key: String, calendar: Calendar = .current) -> Int {
        guard let d = date(from: key, calendar: calendar) else { return 0 }
        return (calendar.component(.weekday, from: d) + 5) % 7
    }

    public static func weekStart(of key: String, calendar: Calendar = .current) -> String {
        adding(days: -dow(key, calendar: calendar), to: key, calendar: calendar)
    }

    public static let dayLabels = ["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"]
    public static let dayNames = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
}
