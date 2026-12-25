import XCTest
@testable import TrackerCore

final class TodoSectionsTests: XCTestCase {
    let home = TodoSection(id: 1, name: "Home"), work = TodoSection(id: 2, name: "Work")
    let today = "2026-12-24"

    func todo(_ id: Int, due: String? = nil, time: String? = nil, in section: Int? = nil, done: Bool = false) -> Todo {
        Todo(id: id, title: "t\(id)", due: due, dueTime: time, done: done, sectionId: section)
    }

    func testBySectionShowsLooseTasksFirstThenEverySectionInOrder() {
        let todos = [todo(1, in: 1), todo(2), todo(3, in: 99), todo(4, in: 1, done: true)]
        let groups = TodoGroup.bySection(todos, sections: [work, home])
        XCTAssertEqual(groups.map(\.title), ["No section", "Work", "Home"])
        XCTAssertEqual(groups.map { $0.todos.map(\.id) }, [[2, 3], [], [1]], "an unknown section counts as none; done tasks are left out")
        XCTAssertEqual(groups.map(\.section), [nil, work, home])
    }

    func testNoSectionGroupIsHiddenWhenEmpty() {
        XCTAssertEqual(TodoGroup.bySection([todo(1, in: 1)], sections: [home]).map(\.title), ["Home"])
    }

    func testInsideASectionTheSoonestComesFirstAndUndatedLast() {
        let todos = [todo(1, in: 1), todo(2, due: "2026-12-30", in: 1), todo(3, due: "2026-12-25", in: 1), todo(4, in: 1),
                     todo(5, due: "2026-12-25", time: "09:00", in: 1)]
        XCTAssertEqual(TodoGroup.bySection(todos, sections: [home])[0].todos.map(\.id), [5, 3, 2, 1, 4])
    }

    func testByDateLeavesOutEmptyGroups() {
        let todos = [todo(1), todo(2, due: "2026-12-20"), todo(3, due: "2027-01-05"), todo(4, due: "2026-12-26"), todo(5, due: today, done: true)]
        let groups = TodoGroup.byDate(todos, today: today)
        XCTAssertEqual(groups.map(\.title), ["From earlier", "Upcoming", "Someday"])
        XCTAssertEqual(groups.map { $0.todos.map(\.id) }, [[2], [4, 3], [1]])
        XCTAssertEqual(TodoGroup.byDate([todo(6, due: today)], today: today).map(\.kind), [.today])
    }

    func testMovingASection() {
        XCTAssertEqual([home, work].moving(2, by: -1), [work, home])
        XCTAssertEqual([home, work].moving(1, by: 1), [work, home])
        XCTAssertNil([home, work].moving(1, by: -1))
        XCTAssertNil([home, work].moving(2, by: 1))
        XCTAssertNil([home].moving(9, by: 1))
    }

    func testTodosFromAServerWithoutSectionsStillDecode() throws {
        XCTAssertNil(try decode(Todo.self, #"{"id":1,"title":"x"}"#).sectionId)
        XCTAssertNil(try decode(Todo.self, #"{"id":1,"title":"x","sectionId":null}"#).sectionId)
        XCTAssertEqual(try decode(Todo.self, #"{"id":1,"title":"x","sectionId":4}"#).sectionId, 4)
        XCTAssertEqual(try decode(TodoSection.self, #"{"id":4,"name":"Home","position":2}"#), TodoSection(id: 4, name: "Home"))
    }
}
