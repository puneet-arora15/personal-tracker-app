import Foundation
import XCTest
@testable import TrackerCore

final class HealthDataTests: XCTestCase {
    private func seg(_ d1: String, _ t1: String, _ d2: String, _ t2: String, _ stage: SleepSegment.Stage, _ source: String = "watch") -> SleepSegment {
        SleepSegment(start: at(d1, t1), end: at(d2, t2), stage: stage, source: source)
    }

    func testANightBelongsToTheDayItEndsAndANapIsNotAddedToIt() throws {
        let nights = SleepNight.byDay([
            seg("2026-12-21", "23:40", "2026-12-22", "02:00", .core),
            seg("2026-12-22", "02:00", "2026-12-22", "03:00", .deep),
            seg("2026-12-22", "03:00", "2026-12-22", "03:10", .awake),
            seg("2026-12-22", "03:10", "2026-12-22", "06:30", .rem),
            seg("2026-12-22", "14:00", "2026-12-22", "14:40", .core),
        ], calendar: london)
        XCTAssertEqual(Array(nights.keys), ["2026-12-22"])
        let n = try XCTUnwrap(nights["2026-12-22"])
        XCTAssertEqual(n.start, at("2026-12-21", "23:40"))
        XCTAssertEqual(n.end, at("2026-12-22", "06:30"))
        XCTAssertEqual([n.asleepMin, n.coreMin, n.deepMin, n.remMin, n.awakeMin], [400, 140, 60, 200, 10])
    }

    func testTwoSourcesForOneNightAreNotAddedUpAndOverlapsCountOnce() throws {
        let nights = SleepNight.byDay([
            seg("2026-12-22", "00:00", "2026-12-22", "04:00", .asleep, "phone"),
            seg("2026-12-22", "03:00", "2026-12-22", "07:00", .asleep, "phone"),
            seg("2026-12-22", "00:10", "2026-12-22", "06:50", .core, "watch"),
        ], calendar: london)
        let n = try XCTUnwrap(nights["2026-12-22"])
        XCTAssertEqual(n.asleepMin, 420)
        XCTAssertNil(n.deepMin, "no stages from this source")
    }

    func testOnlyAwakeIsNoNight() {
        XCTAssertTrue(SleepNight.byDay([seg("2026-12-22", "00:00", "2026-12-22", "01:00", .awake)], calendar: london).isEmpty)
    }

    func testFirstSyncGoesBack90DaysAndLaterOnesRepeatAFewDays() {
        let first = HealthSync.batches(lastSynced: nil, today: "2026-12-25", calendar: london)
        XCTAssertEqual(first.map(\.count), [30, 30, 30])
        XCTAssertEqual(first.last?.last, "2026-12-25")
        XCTAssertEqual(HealthSync.batches(lastSynced: "2026-12-25", today: "2026-12-25", calendar: london), [["2026-12-23", "2026-12-24", "2026-12-25"]])
        XCTAssertEqual(HealthSync.batches(lastSynced: "2026-12-20", today: "2026-12-25", calendar: london).first?.first, "2026-12-18")
        XCTAssertEqual(HealthSync.batches(lastSynced: "2020-01-01", today: "2026-12-25", calendar: london).flatMap { $0 }.count, 90)
        XCTAssertEqual(HealthSync.batches(lastSynced: "2027-01-05", today: "2026-12-25", calendar: london).first?.last, "2026-12-25", "the phone's date was wrong before")
    }

    func testDaysWithoutDataAreNotSentSoTheServerKeepsWhatItHas() async throws {
        let mock = MockTransport()
        let api = try XCTUnwrap(TrackerAPI(baseURL: "http://x", apiKey: "k", transport: mock))
        let workoutStart = at("2026-12-24", "07:20")
        let found = try await HealthSync.run(lastSynced: "2026-12-25", today: "2026-12-25", api: api, calendar: london) { keys in
            var days = keys.map { HealthDay(date: $0) }
            days[2].steps = 1200
            return .init(days: days, workouts: [HealthWorkout(id: "w", name: "Run", start: workoutStart, duration: 1810, calendar: london)])
        }
        XCTAssertTrue(found)
        let body = mock.bodyJSON()
        let days = try XCTUnwrap(body["days"] as? [[String: Any]])
        XCTAssertEqual(days.map { $0["date"] as? String }, ["2026-12-24", "2026-12-25"], "the 23rd had nothing; the 24th has a workout")
        XCTAssertNil(days[1]["asleepMin"])
        let workout = try XCTUnwrap((body["workouts"] as? [[String: Any]])?.first)
        XCTAssertEqual(workout["start"] as? String, "2026-12-24 07:20")
        XCTAssertEqual(workout["minutes"] as? Int, 30)

        mock.requests = []
        let nothing = try await HealthSync.run(lastSynced: nil, today: "2026-12-25", api: api, calendar: london) { .init(days: $0.map { HealthDay(date: $0) }, workouts: []) }
        XCTAssertFalse(nothing)
        XCTAssertTrue(mock.requests.isEmpty)
    }

    func testWords() {
        XCTAssertEqual(HealthStats.duration(425), "7h 05m")
        XCTAssertEqual(HealthStats.versusPlan(3), "as planned")
        XCTAssertEqual(HealthStats.versusPlan(-20), "20 min earlier than planned")
        XCTAssertEqual(HealthStats.versusPlan(75), "1h 15m later than planned")
    }
}
