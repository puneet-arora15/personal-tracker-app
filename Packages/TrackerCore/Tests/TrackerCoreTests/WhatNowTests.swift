import XCTest
@testable import TrackerCore

final class WhatNowTests: XCTestCase {
    let today = "2026-12-24"
    let now = Date(timeIntervalSince1970: 1_000_000)

    func todo(_ id: Int, due: String? = nil, priority: String = "normal", in section: Int? = nil, done: Bool = false, step minutes: Int? = nil) -> Todo {
        Todo(id: id, title: "t\(id)", due: due, priority: priority, done: done, sectionId: section,
             steps: minutes.map { [TodoStep(title: "s\(id)", minutes: $0)] } ?? [])
    }

    /// Skips each pick in turn, which gives the whole order.
    func order(_ todos: [Todo], sections: [TodoSection] = [], free: Int? = nil) -> [Int] {
        var skipped: Set<Int> = [], out: [Int] = []
        while let t = WhatNow.pick(from: todos, sections: sections, today: today, freeMinutes: free, skipped: skipped, calendar: london) {
            out.append(t.id)
            skipped.insert(t.id)
        }
        return out
    }

    // MARK: picking

    func testMostUrgentFirst() {
        let todos = [todo(1, priority: "low"), todo(2), todo(3, due: "2027-03-01"), todo(4, due: "2026-12-31"), todo(5, priority: "high"),
                     todo(6, due: today), todo(7, due: "2026-12-20"), todo(8, due: today, priority: "high"), todo(9, done: true)]
        XCTAssertEqual(order(todos), [8, 7, 6, 5, 4, 3, 2, 1])
    }

    func testWhatFitsTheTimeLeftComesFirst() {
        let todos = [todo(1, due: today, step: 30), todo(2, step: 5), todo(3)]
        XCTAssertEqual(order(todos, free: 10), [2, 3, 1], "no estimate counts as fitting")
        XCTAssertEqual(order(todos, free: 30), [1, 2, 3])
        XCTAssertEqual(order(todos, free: nil), [1, 2, 3])
    }

    func testGroceriesAreNotSomethingToDoNow() {
        let shop = TodoSection(id: 1, name: "Grocery list"), home = TodoSection(id: 2, name: "Home")
        XCTAssertEqual(order([todo(1, in: 1), todo(2, in: 2)], sections: [shop, home]), [2])
        XCTAssertNil(WhatNow.pick(from: [todo(1, in: 1)], sections: [shop], today: today, freeMinutes: nil))
    }

    func testFreeMinutesRunToTheEndOfTheBlockOrTheStartOfTheNext() {
        let plan = DayPlan(date: today, blocks: [block(1, "10:00", "Work", end: "12:00"), block(2, "12:30", "Lunch", end: "13:00")], calendar: london)
        XCTAssertEqual(WhatNow.freeMinutes(plan: plan, now: at(today, "11:35")), 25)
        XCTAssertEqual(WhatNow.freeMinutes(plan: plan, now: at(today, "12:10")), 20)
        XCTAssertNil(WhatNow.freeMinutes(plan: plan, now: at(today, "14:00")))
        XCTAssertNil(WhatNow.freeMinutes(plan: nil, now: now))
    }

    // MARK: steps

    func testFinishingStepsFinishesTheTaskWithTheLastOne() {
        var t = Todo(id: 1, title: "Form", steps: [TodoStep(title: "a", minutes: 2, done: true), TodoStep(title: "b", minutes: 8), TodoStep(title: "c")])
        XCTAssertEqual(t.stepsLine, "1 of 3 · Next: b (8 min)")
        t = t.finishingNextStep()
        XCTAssertFalse(t.done)
        XCTAssertEqual(t.stepsLine, "2 of 3 · Next: c")
        t = t.finishingNextStep()
        XCTAssertTrue(t.done)
        XCTAssertEqual(t.stepsLine, "3 of 3 steps done")
        XCTAssertTrue(todo(2).finishingNextStep().done)
        XCTAssertNil(todo(2).stepsLine)
    }

    func testCleanedStepsAreWithinTheServersLimits() {
        let steps = [TodoStep(title: "  "), TodoStep(title: " a ", minutes: 0), TodoStep(title: String(repeating: "x", count: 200), minutes: 999, done: true)]
        let clean = TodoStep.cleaned(steps)
        XCTAssertEqual(clean.map(\.title.count), [1, 120])
        XCTAssertEqual(clean.map(\.minutes), [1, 240])
        XCTAssertEqual(clean.map(\.done), [false, true])
        XCTAssertEqual(TodoStep.cleaned(Array(repeating: TodoStep(title: "x"), count: 20)).count, 12)
    }

    func testTodosFromAServerWithoutStepsStillDecode() throws {
        XCTAssertEqual(try decode(Todo.self, #"{"id":1,"title":"x"}"#).steps, [])
        XCTAssertEqual(try decode(Todo.self, #"{"id":1,"title":"x","steps":[{"title":"a","minutes":null,"done":true}]}"#).steps, [TodoStep(title: "a", done: true)])
    }

    // MARK: timer

    func testTimerRunsForTheStepsEstimate() {
        XCTAssertEqual(FocusTimer(todo: todo(1, step: 7), start: now).end, now.addingTimeInterval(7 * 60))
        XCTAssertEqual(FocusTimer(todo: todo(1), start: now).end, now.addingTimeInterval(10 * 60))
    }

    func testFiveMoreMinutesCountFromNowOnceTimeIsUp() {
        let t = FocusTimer(todo: todo(1), start: now)
        XCTAssertEqual(t.extended(at: now.addingTimeInterval(60)).end, now.addingTimeInterval(15 * 60))
        let late = now.addingTimeInterval(3600)
        XCTAssertTrue(t.isOver(at: late))
        XCTAssertEqual(t.extended(at: late).end, late.addingTimeInterval(300))
    }

    func testTimerEndsWhenItsStepIsNoLongerTheNextOne() {
        let task = todo(1, step: 5)
        let t = FocusTimer(todo: task, start: now)
        XCTAssertEqual(t.todo(in: [task]), task)
        XCTAssertNil(t.todo(in: [task.finishingNextStep()]))
        XCTAssertNil(t.todo(in: [todo(1)]))
        XCTAssertNil(t.todo(in: []))
    }

    func testReplanningKeepsTheTimersNotification() {
        XCTAssertEqual(BackgroundRefresh.obsolete(pending: [BackgroundRefresh.focusID, "test"], planned: []), ["test"])
    }
}
