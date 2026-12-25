import Foundation
import HealthKit
import TrackerCore

/// Reads Apple Health. Never writes to it.
final class HealthService {
    static let shared = HealthService()
    private let store = HKHealthStore()

    private static let bpm = HKUnit.count().unitDivided(by: .minute())
    private static let readTypes: Set<HKObjectType> = [
        HKCategoryType(.sleepAnalysis), HKObjectType.workoutType(), HKQuantityType(.heartRate),
        HKQuantityType(.stepCount), HKQuantityType(.activeEnergyBurned), HKQuantityType(.appleExerciseTime),
        HKQuantityType(.restingHeartRate), HKQuantityType(.heartRateVariabilitySDNN),
    ]

    /// iOS asks once and never says what was refused; what was refused just reads as empty.
    func requestAccess() async throws { try await store.requestAuthorization(toShare: [], read: Self.readTypes) }

    /// `keys` are consecutive days, oldest first.
    func read(days keys: [String]) async throws -> HealthSync.Reading {
        guard let first = keys.first, let last = keys.last, let from = DateKey.date(from: first) else { return .init(days: [], workouts: []) }
        let to = DateKey.instant(last, minutes: 1440)
        async let steps = daily(.stepCount, .count(), .cumulativeSum, from, to)
        async let kcal = daily(.activeEnergyBurned, .kilocalorie(), .cumulativeSum, from, to)
        async let exercise = daily(.appleExerciseTime, .minute(), .cumulativeSum, from, to)
        async let restingHR = daily(.restingHeartRate, Self.bpm, .discreteAverage, from, to)
        async let hrv = daily(.heartRateVariabilitySDNN, .secondUnit(with: .milli), .discreteAverage, from, to)
        async let slept = nights(from, to)
        async let found = workouts(from, to)
        let (s, k, e, r, v, n, w) = try await (steps, kcal, exercise, restingHR, hrv, slept, found)
        let days = keys.map { key in
            var d = HealthDay(date: key)
            d.steps = s[key]; d.activeKcal = k[key]; d.exerciseMin = e[key]; d.restingHR = r[key]; d.hrv = v[key]
            if let night = n[key] { d.setSleep(night) }
            return d
        }
        return .init(days: days, workouts: w)
    }

    /// One value per day. Health merges the phone's and the watch's counts, so steps aren't counted twice.
    private func daily(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, _ options: HKStatisticsOptions, _ from: Date, _ to: Date) async throws -> [String: Double] {
        let inRange = HKQuery.predicateForSamples(withStart: from, end: to, options: .strictStartDate)
        let query = HKStatisticsCollectionQueryDescriptor(predicate: .quantitySample(type: HKQuantityType(id), predicate: inRange),
                                                          options: options, anchorDate: from, intervalComponents: DateComponents(day: 1))
        var out: [String: Double] = [:]
        for day in try await query.result(for: store).statistics() {
            let value = options == .cumulativeSum ? day.sumQuantity() : day.averageQuantity()
            if let value { out[DateKey.string(from: day.startDate)] = value.doubleValue(for: unit) }
        }
        return out
    }

    /// Starts a day early, because the first night began the evening before.
    private func nights(_ from: Date, _ to: Date) async throws -> [String: SleepNight] {
        let inRange = HKQuery.predicateForSamples(withStart: from.addingTimeInterval(-24 * 60 * 60), end: to, options: [])
        let query = HKSampleQueryDescriptor(predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: inRange)],
                                            sortDescriptors: [SortDescriptor(\.startDate)])
        return SleepNight.byDay(try await query.result(for: store).compactMap(Self.segment))
    }

    private static func segment(_ s: HKCategorySample) -> SleepSegment? {
        let stage: SleepSegment.Stage
        switch HKCategoryValueSleepAnalysis(rawValue: s.value) {
        case .awake: stage = .awake
        case .asleepCore: stage = .core
        case .asleepDeep: stage = .deep
        case .asleepREM: stage = .rem
        case .asleepUnspecified: stage = .asleep
        default: return nil   // in bed isn't asleep
        }
        return SleepSegment(start: s.startDate, end: s.endDate, stage: stage, source: s.sourceRevision.source.bundleIdentifier)
    }

    private func workouts(_ from: Date, _ to: Date) async throws -> [HealthWorkout] {
        let inRange = HKQuery.predicateForSamples(withStart: from, end: to, options: .strictStartDate)
        let query = HKSampleQueryDescriptor(predicates: [.workout(inRange)], sortDescriptors: [SortDescriptor(\.startDate)])
        return try await query.result(for: store).map { w in
            let heart = w.statistics(for: HKQuantityType(.heartRate))
            return HealthWorkout(id: w.uuid.uuidString, name: Self.name(w.workoutActivityType), start: w.startDate, duration: w.duration,
                                 kcal: w.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: .kilocalorie()),
                                 avgHR: heart?.averageQuantity()?.doubleValue(for: Self.bpm), maxHR: heart?.maximumQuantity()?.doubleValue(for: Self.bpm))
        }
    }

    private static func name(_ type: HKWorkoutActivityType) -> String {
        switch type {
        case .traditionalStrengthTraining, .functionalStrengthTraining: return "Strength training"
        case .coreTraining: return "Core training"
        case .highIntensityIntervalTraining: return "HIIT"
        case .badminton: return "Badminton"
        case .walking: return "Walk"
        case .running: return "Run"
        case .hiking: return "Hike"
        case .cycling: return "Cycling"
        case .rowing: return "Rowing"
        case .elliptical: return "Elliptical"
        case .stairClimbing: return "Stair climbing"
        case .swimming: return "Swim"
        case .yoga: return "Yoga"
        case .cooldown: return "Cooldown"
        default: return "Workout"
        }
    }
}
