import XCTest
@testable import TrackerCore

final class DayPlanTests: XCTestCase {
    func testDecodesARealServerDay() throws {
        let blocks = try fixtureBlocks()
        XCTAssertEqual(blocks.count, 14)
        XCTAssertEqual(blocks.filter(\.isBookend).count, 1)           // only the opening sleep is flagged
        XCTAssertEqual(blocks.filter(\.isMidnightClose).count, 1)      // the closing sleep starts at 24:00
        XCTAssertEqual(blocks.filter(\.isGym).count, 1)
        XCTAssertTrue(blocks.allSatisfy { $0.serverID != nil })
    }

    func testNoBlockEndsAfterTheNextOneStarts_andRealGapsAreKept() throws {
        let plan = try fixturePlan()
        let seg = plan.segments
        for i in 0..<(seg.count - 1) { XCTAssertLessThanOrEqual(seg[i].end, seg[i + 1].start, seg[i].block.title) }
        // Breakfast is labelled 8:50–9:50 AM and Work starts at 10:00, so there is a real 10-minute gap.
        let breakfast = try XCTUnwrap(plan.segments.first { $0.block.title.hasPrefix("Breakfast") })
        XCTAssertEqual(breakfast.end, at(plan.date, "09:50"))
        XCTAssertNil(plan.current(at: at(plan.date, "09:55")))
        XCTAssertEqual(seg.first?.start, at(plan.date, "00:00"))
        XCTAssertEqual(seg.last?.start, at(plan.date, "24:00"))   // the closing sleep bookend starts at midnight
    }

    func testCurrentAndNext() throws {
        let plan = try fixturePlan(), d = plan.date
        XCTAssertEqual(plan.current(at: at(d, "07:00"))?.block.title, "GYM — Upper Push")
        XCTAssertEqual(plan.next(after: at(d, "07:00"))?.block.title, "Sauna + Steam")
        XCTAssertEqual(plan.current(at: at(d, "13:00"))?.block.title, "Work")   // boundary belongs to the block that starts
        XCTAssertEqual(plan.current(at: at(d, "12:59"))?.block.title, "Lunch")
        XCTAssertEqual(plan.current(at: at(d, "23:30"))?.block.title, "Wind Down")
    }

    func testSleepIsOnlyReturnedWhenAskedFor() throws {
        let plan = try fixturePlan(), d = plan.date
        XCTAssertNil(plan.current(at: at(d, "03:00")))
        XCTAssertEqual(plan.current(at: at(d, "03:00"), includeBookends: true)?.block.title, "Sleep")
        XCTAssertEqual(plan.next(after: at(d, "03:00"))?.block.title, "Morning Routine")
        XCTAssertNil(plan.next(after: at(d, "23:30")))   // the 24:00 Sleep block is never "next"
        XCTAssertEqual(plan.current(at: at(d, "23:59"))?.block.title, "Wind Down")   // runs to midnight
    }

    func testExplicitEndTimeLeavesAGap() {
        let plan = DayPlan(date: "2026-12-22", blocks: [block(1, "09:00", "Call", end: "09:30"), block(2, "10:00", "Work")], calendar: london)
        XCTAssertEqual(plan.current(at: at("2026-12-22", "09:15"))?.block.title, "Call")
        XCTAssertNil(plan.current(at: at("2026-12-22", "09:45")))
        XCTAssertEqual(plan.next(after: at("2026-12-22", "09:45"))?.block.title, "Work")
    }

    func testBadEndTimeFallsBackToNextStart() {
        let plan = DayPlan(date: "2026-12-22", blocks: [block(1, "09:00", "A", end: "08:00"), block(2, "10:00", "B")], calendar: london)
        XCTAssertEqual(plan.segments[0].end, at("2026-12-22", "10:00"))
    }

    func testBlocksAreSortedAndEqualStartsKeepOrder() {
        let plan = DayPlan(date: "2026-12-22", blocks: [block(3, "10:00", "C"), block(1, "6:30", "A"), block(2, "10:00", "B")], calendar: london)
        XCTAssertEqual(plan.blocks.map(\.title), ["A", "C", "B"])
    }

    func testEmptyDay() {
        let plan = DayPlan(date: "2026-12-22", blocks: [], calendar: london)
        XCTAssertNil(plan.current(at: at("2026-12-22", "12:00")))
        XCTAssertNil(plan.next(after: at("2026-12-22", "12:00")))
    }
}
