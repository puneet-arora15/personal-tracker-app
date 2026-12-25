import Foundation

/// A named group on the to-do list. The server returns them in list order.
public struct TodoSection: Codable, Hashable, Identifiable, Sendable {
    /// What `sectionId` is set to when a to-do should be in no section.
    public static let none = 0
    public static let maxNameLength = 40

    public var id: Int
    public var name: String
    public init(id: Int, name: String) { self.id = id; self.name = name }
}

/// One heading on the Tasks screen with the open to-dos under it.
public struct TodoGroup: Hashable, Identifiable, Sendable {
    public enum Kind: Hashable, Sendable { case overdue, today, upcoming, someday, noSection, section(TodoSection) }
    public var kind: Kind
    public var todos: [Todo]
    public var id: Kind { kind }

    public init(kind: Kind, todos: [Todo]) { self.kind = kind; self.todos = todos }

    public var title: String {
        switch kind {
        case .overdue: return "From earlier"
        case .today: return "Today"
        case .upcoming: return "Upcoming"
        case .someday: return "Someday"
        case .noSection: return "No section"
        case .section(let s): return s.name
        }
    }

    public var section: TodoSection? {
        if case .section(let s) = kind { return s }
        return nil
    }

    /// By due date. Empty groups are left out.
    public static func byDate(_ todos: [Todo], today: String) -> [TodoGroup] {
        let open = byDue(todos.filter { !$0.done })
        return [
            TodoGroup(kind: .overdue, todos: open.filter { $0.isOverdue(today: today) }),
            TodoGroup(kind: .today, todos: open.filter { $0.due == today }),
            TodoGroup(kind: .upcoming, todos: open.filter { ($0.due ?? "") > today }),
            TodoGroup(kind: .someday, todos: open.filter { $0.due == nil }),
        ].filter { !$0.todos.isEmpty }
    }

    /// To-dos without a section first (Siri and Google Home add them that way), then every section, empty ones included.
    public static func bySection(_ todos: [Todo], sections: [TodoSection]) -> [TodoGroup] {
        let open = byDue(todos.filter { !$0.done })
        let known = Set(sections.map(\.id))
        let loose = open.filter { t in t.sectionId.map { !known.contains($0) } ?? true }
        return (loose.isEmpty ? [] : [TodoGroup(kind: .noSection, todos: loose)])
            + sections.map { s in TodoGroup(kind: .section(s), todos: open.filter { $0.sectionId == s.id }) }
    }

    /// Soonest first, undated last; otherwise the order they came in.
    static func byDue(_ todos: [Todo]) -> [Todo] {
        func key(_ t: Todo) -> (String, String) { (t.due ?? "9999", t.dueTime ?? "99") }
        return todos.enumerated().sorted { a, b in
            let (x, y) = (key(a.element), key(b.element))
            return x == y ? a.offset < b.offset : x < y
        }.map(\.element)
    }
}

extension Array where Element == TodoSection {
    /// The list with one section moved up (-1) or down (+1), or nil when it can't go further.
    public func moving(_ id: Int, by step: Int) -> [TodoSection]? {
        guard let from = firstIndex(where: { $0.id == id }), indices.contains(from + step) else { return nil }
        var out = self
        out.swapAt(from, from + step)
        return out
    }
}
