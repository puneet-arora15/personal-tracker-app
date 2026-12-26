import XCTest
@testable import TrackerCore

final class FreeTimeTests: XCTestCase {
    let day = "2026-12-25"

    func plan(_ blocks: [Block]) -> DayPlan { DayPlan(date: day, blocks: blocks, calendar: london) }
    func sleep(_ label: String) -> Block { Block(serverID: 99, time: "24:00", endTime: nil, label: label, title: "Sleep", emoji: "", items: []) }
    func slot(_ start: String, _ end: String) -> FreeSlot { FreeSlot(date: day, start: TimeOfDay(start)!, end: TimeOfDay(end)!) }
    func todo(_ id: Int, due: String? = nil, steps: [Int?] = []) -> Todo {
        Todo(id: id, title: "t\(id)", due: due, priority: "normal", done: false, sectionId: nil, steps: steps.map { TodoStep(title: "s", minutes: $0) })
    }

    // MARK: finding it

    func testGapsBetweenBlocksAndUpToBedtime() {
        let p = plan([block(1, "00:00", "Sleep", end: "06:00", bookend: true), block(2, "08:00", "A", end: "09:00"), block(3, "09:15", "B", end: "10:00"),
                      block(4, "12:00", "C", end: "21:00"), sleep("10:30 PM–6:30 AM")])
        XCTAssertEqual(p.freeSlots.map(\.label), ["10:00 AM–12:00 PM", "9:00–10:30 PM"], "not before the first block, and not 15 minutes")
        XCTAssertEqual(p.freeSlots.map(\.length), ["2 h", "1 h 30 min"])
        XCTAssertEqual(p.entries.map(\.id), ["block-\(p.segments[1].id)", "block-\(p.segments[2].id)", "free-\(day)|600",
                                             "block-\(p.segments[3].id)", "free-\(day)|1260", "block-\(p.segments[4].id)"], "in the order of the day")
    }

    func testABedtimeAfterMidnightLeavesTheEveningFreeUntilMidnight() {
        XCTAssertEqual(plan([block(1, "20:00", "A", end: "22:00"), sleep("1:00–9:00 AM")]).freeSlots, [slot("22:00", "24:00")])
        XCTAssertEqual(plan([block(1, "20:00", "A", end: "22:00")]).freeSlots, [slot("22:00", "24:00")])
        XCTAssertEqual(plan([sleep("11:30 PM–6:30 AM")]).freeSlots, [])
    }

    func testTheRealDayHasNoFreeTime() throws { XCTAssertEqual(try fixturePlan().freeSlots, []) }

    func testWhatIsLeftOfIt() {
        let s = slot("10:00", "12:00")
        XCTAssertEqual(s.remaining(at: at(day, "09:00"), calendar: london), s)
        XCTAssertEqual(s.remaining(at: at(day, "10:31"), calendar: london), slot("10:35", "12:00"))
        XCTAssertNil(s.remaining(at: at(day, "11:58"), calendar: london))
        XCTAssertEqual(s.remaining(at: at("2026-12-24", "18:00"), calendar: london), s, "a later day is all still to come")
        XCTAssertNil(s.remaining(at: at("2026-12-26", "08:00"), calendar: london))
    }

    // MARK: filling it

    func testHowLongATaskGets() {
        XCTAssertEqual(FreeTime.minutes(for: todo(1), in: slot("10:00", "12:00")), 30)
        XCTAssertEqual(FreeTime.minutes(for: todo(1), in: slot("10:00", "10:20")), 20)
        XCTAssertEqual(FreeTime.minutes(for: todo(1, steps: [10, 25]), in: slot("10:00", "12:00")), 35)
        XCTAssertEqual(FreeTime.minutes(for: todo(1, steps: [10, 25]), in: slot("10:00", "10:20")), 20, "a start on it")
        XCTAssertNil(FreeTime.minutes(for: todo(1, steps: [60]), in: slot("10:00", "10:20")))
    }

    func testTasksThatFit_mostUrgentFirst_withoutThosePlannedAlready() {
        let todos = [todo(1), todo(2, due: day), todo(3, steps: [90]), todo(4, due: day)]
        let fitting = FreeTime.tasks(todos, sections: [], blocks: [block(1, "15:00", "t4")], today: day, slot: slot("10:00", "11:00"), calendar: london)
        XCTAssertEqual(fitting.map(\.id), [2, 1])
    }

    func testTheBlockForATask() throws {
        let op = try XCTUnwrap(FreeTime.op(for: todo(1), in: slot("23:30", "24:00")))
        XCTAssertEqual([op.date, op.time, op.endTime, op.title], [day, "23:30", "24:00", "t1"])
    }
}
