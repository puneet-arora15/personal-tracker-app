import Foundation

/// What the Lock Screen widget shows from one moment until the next change.
public struct WidgetMoment: Equatable, Sendable {
    public struct Slot: Equatable, Sendable {
        public var title: String
        public var start: Date
        public var end: Date
        public init(title: String, start: Date, end: Date) { self.title = title; self.start = start; self.end = end }
    }

    public var date: Date
    /// The block running now; nil is free time.
    public var now: Slot?
    /// The block that starts next; nil when the schedule the widget has ends first.
    public var next: Slot?
    /// The widget has no schedule for this moment: signed out, or the app hasn't refreshed it for days.
    public var isMissing: Bool

    public init(date: Date, now: Slot? = nil, next: Slot? = nil, isMissing: Bool = false) {
        self.date = date; self.now = now; self.next = next; self.isMissing = isMissing
    }
}

/// The schedule the app hands to the widget: today and the days after it, holding only what the widget needs.
/// Kept as wall-clock blocks, not instants, so a change of time zone moves them as it does in the app.
public struct WidgetSchedule: Codable, Equatable, Sendable {
    public struct Day: Codable, Equatable, Sendable {
        public var date: String
        public var blocks: [Block]
        public init(date: String, blocks: [Block]) {
            self.date = date
            self.blocks = blocks.map {
                Block(serverID: $0.serverID, time: $0.time, endTime: $0.endTime, label: $0.label, title: $0.title, emoji: $0.emoji, isBookend: $0.isBookend)
            }
        }
    }

    public private(set) var days: [Day]

    /// Keeps the days up to the first missing one, so a day that never loaded isn't shown as free time.
    public init(days: [Day], calendar: Calendar = .current) {
        var run: [Day] = []
        for day in days.sorted(by: { $0.date < $1.date }) {
            if let last = run.last, DateKey.adding(days: 1, to: last.date, calendar: calendar) != day.date { break }
            run.append(day)
        }
        self.days = run
    }

    /// The schedule for [today] and the two days after it. A day the app hasn't loaded keeps what [previous] had.
    public static func current(today: String, loaded: [String: [Block]], previous: WidgetSchedule?, calendar: Calendar = .current) -> WidgetSchedule? {
        let days = (0...2).compactMap { offset -> Day? in
            let key = DateKey.adding(days: offset, to: today, calendar: calendar)
            if let blocks = loaded[key] { return Day(date: key, blocks: blocks) }
            return previous?.days.first { $0.date == key }
        }
        guard days.first?.date == today else { return nil }
        return WidgetSchedule(days: days, calendar: calendar)
    }

    /// One moment for [now] and one for every later change, ending with a "missing" one when the schedule runs out.
    public func moments(from now: Date, calendar: Calendar = .current) -> [WidgetMoment] {
        guard let first = days.first, let last = days.last else { return [WidgetMoment(date: now, isMissing: true)] }
        let from = DateKey.instant(first.date, minutes: 0, calendar: calendar)
        let until = DateKey.instant(last.date, minutes: 1440, calendar: calendar)
        guard now >= from, now < until else { return [WidgetMoment(date: now, isMissing: true)] }

        // Sleep included: it is what is on at night, and what follows the last block of the evening.
        let segments = days.flatMap { DayPlan(date: $0.date, blocks: $0.blocks, calendar: calendar).segments }
        let changes = Set(segments.flatMap { [$0.start, $0.end] }).filter { $0 > now && $0 < until }.sorted()
        func slot(_ s: Segment) -> WidgetMoment.Slot { .init(title: s.block.displayTitle, start: s.start, end: s.end) }
        return ([now] + changes).map { date in
            WidgetMoment(date: date,
                         now: segments.last { $0.contains(date) }.map(slot),
                         next: segments.first { $0.start > date }.map(slot))
        } + [WidgetMoment(date: until, isMissing: true)]
    }
}

/// The folder the app and its widget share, and the two files in it.
public struct WidgetStore: Sendable {
    /// The widget's `kind`, by which the app finds and reloads it.
    public static let kind = "now-next"
    private static let widgetProduct = ".TrackerWidget"

    private let folder: URL
    public init(folder: URL) { self.folder = folder }

    /// The App Groups that a signing profile (embedded.mobileprovision) grants: a property list inside a signed wrapper.
    public static func groups(inProfile data: Data) -> [String] {
        guard let start = data.range(of: Data("<?xml".utf8))?.lowerBound,
              let end = data.range(of: Data("</plist>".utf8), in: start..<data.endIndex)?.upperBound,
              let plist = try? PropertyListSerialization.propertyList(from: data.subdata(in: start..<end), format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any] else { return [] }
        return entitlements["com.apple.security.application-groups"] as? [String] ?? []
    }

    /// The App Group's name if the profile doesn't say. xtool puts the same signing prefix on the group as on the app's
    /// bundle id ("XTL-….com.puneet.tracker"), so the name in Support/*.entitlements is not the one to ask for.
    public static func groupID(bundleID: String) -> String {
        "group." + (bundleID.hasSuffix(widgetProduct) ? String(bundleID.dropLast(widgetProduct.count)) : bundleID)
    }

    #if canImport(Darwin)
    /// nil when the app was signed without the App Group.
    public static var shared: WidgetStore? {
        for id in profileGroups + [groupID(bundleID: Bundle.main.bundleIdentifier ?? "")] {
            if let folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) { return WidgetStore(folder: folder) }
        }
        return nil
    }

    private static var profileGroups: [String] {
        let url = Bundle.main.bundleURL.appendingPathComponent("embedded.mobileprovision")
        return (try? Data(contentsOf: url)).map(groups(inProfile:)) ?? []
    }

    /// What this app was signed with, for the diagnose report.
    public static var sharingReport: String {
        let groups = profileGroups
        return "App Groups in the signing profile: \(groups.isEmpty ? "NONE" : groups.joined(separator: ", "))\n"
            + "   expected: \(groupID(bundleID: Bundle.main.bundleIdentifier ?? "?"))\n"
            + "   shared folder opens: \(shared != nil)   widget has drawn: \(shared?.hasDrawn ?? false)"
    }
    #endif

    private var scheduleFile: URL { folder.appendingPathComponent("widget-schedule.json") }
    private var drawnFile: URL { folder.appendingPathComponent("widget-drawn") }

    public func read() -> WidgetSchedule? {
        (try? Data(contentsOf: scheduleFile)).flatMap { try? JSONDecoder().decode(WidgetSchedule.self, from: $0) }
    }

    /// Returns whether the widget has something new to draw.
    public func write(_ schedule: WidgetSchedule) -> Bool {
        guard schedule != read(), let data = try? JSONEncoder().encode(schedule) else { return false }
        return (try? data.write(to: scheduleFile, options: .atomic)) != nil
    }

    /// For signing out.
    public func clear() {
        try? FileManager.default.removeItem(at: scheduleFile)
        try? FileManager.default.removeItem(at: drawnFile)
    }

    /// The widget calls this once it has read a schedule, which is the app's only proof that sharing works.
    public func markDrawn() { try? Data().write(to: drawnFile) }
    public var hasDrawn: Bool { FileManager.default.fileExists(atPath: drawnFile.path) }
}
