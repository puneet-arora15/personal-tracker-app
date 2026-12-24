import Foundation

/// The server's /api/stats, decoded leniently (every field has a default).
public struct Stats: Decodable, Sendable {
    public struct WeekCount: Decodable, Sendable { public var weekStart: String; public var count: Int }
    public struct WeekVolume: Decodable, Sendable { public var weekStart: String; public var volume: Double }
    public struct PR: Decodable, Sendable { public var date: String; public var exercise: String; public var reps: Int; public var weight: Double; public var unit: String }
    public struct ExerciseStat: Decodable, Sendable, Identifiable {
        public var id: String; public var name: String; public var maxWeight: Double; public var currentWeight: Double
        public var currentReps: Int; public var lastDate: String; public var sessions: Int
    }
    public struct Weekday: Decodable, Sendable { public var dow: Int; public var count: Int; public var perActiveDay: Double }
    public struct Point: Decodable, Sendable { public var date: String; public var weight: Double }

    public struct Workouts: Decodable, Sendable {
        public var thisWeek = 0, lastWeek = 0, streak = 0
        public var daysSinceLast: Int?
        public var byWeek: [WeekCount] = []
    }
    public struct Strength: Decodable, Sendable {
        public var totalSets = 0, prs = 0
        public var recentPRs: [PR] = []
        public var volumeByWeek: [WeekVolume] = []
        public var exercises: [ExerciseStat] = []
    }
    public struct Consistency: Decodable, Sendable {
        public var total = 0, activeDays = 0
        public var avgPerDay = 0.0
        public var byType: [String: Int] = [:]
        public var byWeekday: [Weekday] = []
    }
    public struct Water: Decodable, Sendable {
        public var avgCount = 0.0, daysHitTarget = 0, daysLogged = 0, bestStreak = 0, target = 10
    }
    public struct WeightStats: Decodable, Sendable {
        public var start: Point?, latest: Point?
        public var change: Double?
        public var series: [Point] = []
    }

    public var workouts = Workouts()
    public var strength = Strength()
    public var consistency = Consistency()
    public var water = Water()
    public var weight = WeightStats()

    enum CodingKeys: String, CodingKey { case workouts, strength, consistency, water, weight }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        workouts = try c.decodeIfPresent(Workouts.self, forKey: .workouts) ?? Workouts()
        strength = try c.decodeIfPresent(Strength.self, forKey: .strength) ?? Strength()
        consistency = try c.decodeIfPresent(Consistency.self, forKey: .consistency) ?? Consistency()
        water = try c.decodeIfPresent(Water.self, forKey: .water) ?? Water()
        weight = try c.decodeIfPresent(WeightStats.self, forKey: .weight) ?? WeightStats()
    }
}
