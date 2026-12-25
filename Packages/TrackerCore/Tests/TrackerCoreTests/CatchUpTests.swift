import XCTest
@testable import TrackerCore

final class CatchUpTests: XCTestCase {
    let today = "2026-12-31"

    func testOnlyOpenTasksFromEarlierDaysOldestFirst() {
        let todos = [Todo(id: 1, title: "a", due: "2026-12-30"), Todo(id: 2, title: "b", due: "2026-12-01"), Todo(id: 3, title: "c", due: today),
                     Todo(id: 4, title: "d"), Todo(id: 5, title: "e", due: "2026-12-02", done: true)]
        XCTAssertEqual(CatchUp.tasks(todos, today: today).map(\.id), [2, 1])
    }

    func testOfferedOnceADayAndOnlyWithSomethingToSort() {
        let old = [Todo(id: 1, title: "a", due: "2026-12-30")]
        XCTAssertTrue(CatchUp.isOffered(old, today: today, lastOffered: ""))
        XCTAssertTrue(CatchUp.isOffered(old, today: today, lastOffered: "2026-12-30"))
        XCTAssertFalse(CatchUp.isOffered(old, today: today, lastOffered: today))
        XCTAssertFalse(CatchUp.isOffered([Todo(id: 1, title: "a", due: today)], today: today, lastOffered: ""))
    }

    func testNewDates() {
        XCTAssertEqual(CatchUp.due(for: .today, today: today, calendar: london), today)
        XCTAssertEqual(CatchUp.due(for: .tomorrow, today: today, calendar: london), "2027-01-01")
        XCTAssertEqual(CatchUp.due(for: .later, today: today, calendar: london), "")
        XCTAssertNil(CatchUp.due(for: .done, today: today, calendar: london))
        XCTAssertNil(CatchUp.due(for: .drop, today: today, calendar: london))
    }
}
