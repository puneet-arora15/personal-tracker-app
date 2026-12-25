import Foundation

/// A stretch of sleep as Apple Health stores it.
public struct SleepSegment: Hashable, Sendable {
    public enum Stage: Sendable { case awake, asleep, core, deep, rem }

    public var start: Date
    public var end: Date
    public var stage: Stage
    /// The app or device that recorded it. Two of them often record the same night.
    public var source: String

    public init(start: Date, end: Date, stage: Stage, source: String) {
        self.start = start; self.end = end; self.stage = stage; self.source = source
    }
}

/// The main sleep of one night, from a single source.
public struct SleepNight: Hashable, Sendable {
    public var start: Date
    public var end: Date
    public var asleepMin: Int
    /// nil when the source doesn't record stages.
    public var deepMin: Int?, remMin: Int?, coreMin: Int?, awakeMin: Int?

    /// Being up for longer than this ends a sleep, so a nap isn't added to the night.
    static let longestBreak: TimeInterval = 2 * 60 * 60

    /// The nights by the day they ended on. When there are several sleeps in a day or several sources for one,
    /// the longest wins; they are never added up, because sources overlap.
    public static func byDay(_ segments: [SleepSegment], calendar: Calendar = .current) -> [String: SleepNight] {
        var nights: [String: SleepNight] = [:]
        for source in Dictionary(grouping: segments, by: \.source).sorted(by: { $0.key < $1.key }).map(\.value) {
            for sleep in split(source) {
                guard let night = SleepNight(sleep) else { continue }
                let day = DateKey.string(from: night.end, calendar: calendar)
                if night.asleepMin > nights[day]?.asleepMin ?? 0 { nights[day] = night }
            }
        }
        return nights
    }

    /// Cuts one source's segments wherever there is a long break.
    private static func split(_ segments: [SleepSegment]) -> [[SleepSegment]] {
        var sleeps: [[SleepSegment]] = []
        var end = Date.distantPast
        for s in segments.sorted(by: { $0.start < $1.start }) where s.end > s.start {
            if s.start.timeIntervalSince(end) > longestBreak { sleeps.append([]) }
            sleeps[sleeps.count - 1].append(s)
            end = max(end, s.end)
        }
        return sleeps
    }

    /// nil when nothing in it is sleep.
    private init?(_ segments: [SleepSegment]) {
        let asleep = segments.filter { $0.stage != .awake }
        guard let first = asleep.map(\.start).min(), let last = asleep.map(\.end).max() else { return nil }
        start = first
        end = last
        asleepMin = Self.minutes(asleep)
        guard asleep.contains(where: { $0.stage != .asleep }) else { return }
        func total(_ stage: SleepSegment.Stage) -> Int { Self.minutes(segments.filter { $0.stage == stage && $0.end > first && $0.start < last }) }
        deepMin = total(.deep); remMin = total(.rem); coreMin = total(.core); awakeMin = total(.awake)
    }

    /// Minutes covered, counting overlaps once.
    private static func minutes(_ segments: [SleepSegment]) -> Int {
        var total: TimeInterval = 0
        var covered = Date.distantPast
        for s in segments.sorted(by: { $0.start < $1.start }) where s.end > covered {
            total += s.end.timeIntervalSince(max(s.start, covered))
            covered = s.end
        }
        return Int((total / 60).rounded())
    }
}

/// One day as it is sent to the server. A missing number means Health had nothing for it.
public struct HealthDay: Encodable, Equatable, Sendable {
    public var date: String
    public var steps: Double?, activeKcal: Double?, exerciseMin: Double?
    public var restingHR: Double?, hrv: Double?
    public private(set) var sleepStart: String?, sleepEnd: String?
    public private(set) var asleepMin: Int?, deepMin: Int?, remMin: Int?, coreMin: Int?, awakeMin: Int?

    public init(date: String) { self.date = date }

    public mutating func setSleep(_ night: SleepNight, calendar: Calendar = .current) {
        let start = DateKey.moment(night.start, calendar: calendar), end = DateKey.moment(night.end, calendar: calendar)
        guard night.asleepMin > 0, start < end else { return }   // the clocks going back can swap a very short one
        sleepStart = start; sleepEnd = end
        asleepMin = night.asleepMin; deepMin = night.deepMin; remMin = night.remMin; coreMin = night.coreMin; awakeMin = night.awakeMin
    }

    var isEmpty: Bool { self == HealthDay(date: date) }
}

public struct HealthWorkout: Encodable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var start: String
    public var minutes: Int
    public var kcal: Double?, avgHR: Double?, maxHR: Double?

    public init(id: String, name: String, start: Date, duration: TimeInterval, kcal: Double? = nil, avgHR: Double? = nil, maxHR: Double? = nil, calendar: Calendar = .current) {
        self.id = id
        self.name = name
        self.start = DateKey.moment(start, calendar: calendar)
        minutes = Int((duration / 60).rounded())
        self.kcal = kcal; self.avgHR = avgHR; self.maxHR = maxHR
    }

    var date: String { String(start.prefix(10)) }
}

/// Copies Apple Health to the tracker server, a stretch of days at a time.
public enum HealthSync {
    /// The server feature this needs.
    public static let capability = "health-data"

    /// How far back the first copy goes.
    static let firstDays = 90
    /// Days read again each time, because a watch can deliver a day's data late.
    static let repeatedDays = 3
    /// The server takes at most 31 days in a request.
    static let daysPerRequest = 30

    public struct Reading: Sendable {
        public var days: [HealthDay]
        public var workouts: [HealthWorkout]
        public init(days: [HealthDay], workouts: [HealthWorkout]) { self.days = days; self.workouts = workouts }
    }

    /// The days to copy, oldest first, in groups that fit in one request.
    static func batches(lastSynced: String?, today: String, calendar: Calendar = .current) -> [[String]] {
        let earliest = DateKey.adding(days: 1 - firstDays, to: today, calendar: calendar)
        let from = lastSynced.map { DateKey.adding(days: 1 - repeatedDays, to: min($0, today), calendar: calendar) } ?? earliest
        var days: [String] = []
        var day = max(from, earliest)
        while day <= today {
            days.append(day)
            day = DateKey.adding(days: 1, to: day, calendar: calendar)
        }
        return stride(from: 0, to: days.count, by: daysPerRequest).map { Array(days[$0..<min($0 + daysPerRequest, days.count)]) }
    }

    /// Returns whether Health had anything. When it didn't, access was probably refused: iOS doesn't tell apps that.
    /// Throws when reading or sending fails; repeating it is safe. Days Health has nothing for are not sent,
    /// so losing access never empties what the server already has.
    public static func run(lastSynced: String?, today: String, api: TrackerAPI, calendar: Calendar = .current,
                           read: ([String]) async throws -> Reading) async throws -> Bool {
        var found = false
        for batch in batches(lastSynced: lastSynced, today: today, calendar: calendar) {
            let reading = try await read(batch)
            let workoutDates = Set(reading.workouts.map(\.date))
            let days = reading.days.filter { !$0.isEmpty || workoutDates.contains($0.date) }
            guard !days.isEmpty else { continue }
            let sent = Set(days.map(\.date))
            try await api.syncHealth(days: days, workouts: reading.workouts.filter { sent.contains($0.date) })
            found = true
        }
        return found
    }
}

/// The server's /api/health-data. Averages are nil when there is nothing to average.
public struct HealthStats: Decodable, Sendable {
    public struct Night: Decodable, Sendable { public var date: String; public var asleepMin: Int }
    public struct Sleep: Decodable, Sendable {
        public var nights: Int, shortNights: Int, plannedNights: Int
        public var avgAsleepMin: Int?, avgDeepMin: Int?, avgRemMin: Int?
        public var avgBed: String?, avgWake: String?
        /// Positive = later than the schedule says.
        public var bedVsPlanMin: Int?, wakeVsPlanMin: Int?
        public var series: [Night]
    }
    public struct Activity: Decodable, Sendable { public var days: Int; public var avgSteps: Int?, avgActiveKcal: Int?, avgExerciseMin: Int? }
    public struct Heart: Decodable, Sendable { public var restingHR: Double?, restingHRBefore: Double?, hrv: Double?, hrvBefore: Double? }
    public struct Workout: Decodable, Sendable { public var date: String, name: String; public var minutes: Int; public var kcal: Int?, avgHR: Int?, maxHR: Int? }
    public struct Workouts: Decodable, Sendable {
        public var count: Int, gymDays: Int, gymDaysRecorded: Int
        public var avgMinutes: Int?
        public var recent: [Workout]
    }
    public struct Comparison: Decodable, Sendable {
        public var key: String
        public var short: Double, rested: Double
        public var shortDays: Int, restedDays: Int
    }
    public struct SleepEffect: Decodable, Sendable { public var splitMin: Int, minDays: Int; public var rows: [Comparison] }

    public var sleep: Sleep
    public var activity: Activity
    public var heart: Heart
    public var workouts: Workouts
    public var sleepEffect: SleepEffect

    public var isEmpty: Bool { sleep.nights == 0 && activity.days == 0 && workouts.count == 0 && heart.restingHR == nil && heart.hrv == nil }

    /// "7h 05m"
    public static func duration(_ minutes: Int) -> String { String(format: "%dh %02dm", minutes / 60, minutes % 60) }

    /// "20 min later than planned", from a difference in minutes.
    public static func versusPlan(_ minutes: Int) -> String {
        if abs(minutes) < 5 { return "as planned" }
        let size = abs(minutes) < 60 ? "\(abs(minutes)) min" : duration(abs(minutes))
        return "\(size) \(minutes > 0 ? "later" : "earlier") than planned"
    }
}
