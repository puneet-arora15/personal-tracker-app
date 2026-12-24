import XCTest
@testable import TrackerCore

final class LiveActivityTests: XCTestCase {
    var plan: DayPlan!
    var d: String { plan.date }
    override func setUpWithError() throws { plan = try fixturePlan() }

    func state(_ now: String, progress: DayProgress = DayProgress()) -> LiveActivityState? {
        LiveActivityPlanner.state(plan: plan, progress: progress, now: at(d, now))
    }

    func testCurrentBlockWithItsTimesAndWhatIsNext() throws {
        let s = try XCTUnwrap(state("07:00", progress: DayProgress(done: 5, total: 20, waterMl: 600, waterTargetMl: 3000)))
        XCTAssertEqual(s.title, "GYM — Upper Push")
        XCTAssertFalse(s.upcoming)
        XCTAssertEqual(s.start, at(d, "06:50"))
        XCTAssertEqual(s.end, at(d, "07:35"))
        XCTAssertEqual(s.nextTitle, "Sauna + Steam")
        XCTAssertEqual(s.nextStart, at(d, "07:35"))
        XCTAssertEqual([s.done, s.total, s.waterMl], [5, 20, 600])
        XCTAssertEqual(s.validUntil, at(d, "07:35"))
    }

    func testNothingWhileAsleep() {
        XCTAssertNil(state("03:00"))
        XCTAssertNil(state("00:00"))
    }

    func testCountsDownToTheNextBlockInAGap() throws {
        let s = try XCTUnwrap(state("09:55"))     // Breakfast ended 9:50, Work starts 10:00
        XCTAssertTrue(s.upcoming)
        XCTAssertEqual(s.title, "Work")
        XCTAssertEqual(s.validUntil, at(d, "10:00"))
    }

    func testLastBlockOfTheEveningAndNothingAfter() throws {
        XCTAssertEqual(try XCTUnwrap(state("23:30")).title, "Wind Down")
        XCTAssertNil(try XCTUnwrap(state("23:30")).nextTitle, "the 24:00 Sleep block is not 'next'")
    }

    func testNextChangeIsWhenTheCurrentBlockEnds() {
        XCTAssertEqual(LiveActivityPlanner.nextChange(plan: plan, now: at(d, "12:10")), at(d, "13:00"))
        XCTAssertNil(LiveActivityPlanner.nextChange(plan: plan, now: at(d, "03:00")))
    }

    func testRestTimerFieldsAreOptionalAndRoundTripThroughJSON() throws {
        var s = try XCTUnwrap(state("07:00"))
        XCTAssertFalse(s.isResting)
        s.restEnd = at(d, "07:02"); s.restLabel = "Chest Press"
        XCTAssertTrue(s.isResting)
        let data = try JSONEncoder().encode(s)
        XCTAssertEqual(try JSONDecoder().decode(LiveActivityState.self, from: data), s)
    }
}
