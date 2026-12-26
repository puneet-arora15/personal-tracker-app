import Foundation

/// Picks the one task to show on "What now?".
public enum WhatNow {
    /// Until the current block ends, or in free time until the next one starts. nil when nothing else is planned.
    public static func freeMinutes(plan: DayPlan?, now: Date) -> Int? {
        guard let plan, let until = plan.current(at: now)?.end ?? plan.next(after: now)?.start else { return nil }
        return Int(until.timeIntervalSince(now) / 60)
    }

    /// Something whose next step fits the time left comes first; a task without an estimate counts as fitting.
    /// Then: due by today, high priority, due within a week, the rest, low priority. Groceries are never picked.
    public static func pick(from todos: [Todo], sections: [TodoSection] = [], today: String, freeMinutes: Int?,
                            skipped: Set<Int> = [], calendar: Calendar = .current) -> Todo? {
        ranked(todos, sections: sections, today: today, freeMinutes: freeMinutes, calendar: calendar).first { !skipped.contains($0.id) }
    }

    /// Every candidate, in the order `pick` would offer them.
    static func ranked(_ todos: [Todo], sections: [TodoSection], today: String, freeMinutes: Int?, calendar: Calendar) -> [Todo] {
        let weekAhead = DateKey.adding(days: 7, to: today, calendar: calendar)
        func urgency(_ t: Todo) -> Int {
            if let due = t.due, due <= today { return 0 }
            if t.priority == "high" { return 1 }
            if let due = t.due, due <= weekAhead { return 2 }
            return t.priority == "low" ? 4 : 3
        }
        func fits(_ t: Todo) -> Bool {
            guard let free = freeMinutes, let needed = t.nextStep?.minutes else { return true }
            return needed <= free
        }
        func rank(_ t: Todo) -> (Int, Int, Int) { (fits(t) ? 0 : 1, urgency(t), t.priority == "high" ? 0 : 1) }
        return TodoGroup.byDue(candidates(todos, sections: sections)).enumerated().sorted { a, b in
            let (x, y) = (rank(a.element), rank(b.element))
            return x == y ? a.offset < b.offset : x < y
        }.map(\.element)
    }

    /// Every task "What now?" may show.
    public static func candidates(_ todos: [Todo], sections: [TodoSection]) -> [Todo] {
        let shopping = Set(sections.filter { ImportList(title: $0.name) == .groceries }.map(\.id))
        return todos.filter { t in !t.done && !(t.sectionId.map(shopping.contains) ?? false) }
    }
}

/// A timer the user started on a task. It is shown only inside the app, with one notification when it ends:
/// Live Activities are for gym rests.
public struct FocusTimer: Codable, Hashable, Sendable {
    /// For a step or task without an estimate.
    public static let defaultMinutes = 10
    public static let extraMinutes = 5

    public var todoID: Int
    public var title: String       // the step, or the task when it has none
    public var start: Date
    public var end: Date

    public init(todo: Todo, start: Date) {
        todoID = todo.id
        title = todo.nextStep?.title ?? todo.title
        self.start = start
        end = start.addingTimeInterval(Double(Self.minutes(for: todo)) * 60)
    }

    public static func minutes(for todo: Todo) -> Int { todo.nextStep?.minutes ?? defaultMinutes }

    public func isOver(at now: Date) -> Bool { now >= end }

    /// Five more minutes, counted from now once the time is up.
    public func extended(at now: Date) -> FocusTimer {
        var t = self
        t.end = max(end, now).addingTimeInterval(Double(Self.extraMinutes) * 60)
        return t
    }

    /// The task being timed, unless it was finished, deleted or changed meanwhile.
    public func todo(in todos: [Todo]) -> Todo? {
        todos.first { $0.id == todoID && !$0.done && ($0.nextStep?.title ?? $0.title) == title }
    }
}
