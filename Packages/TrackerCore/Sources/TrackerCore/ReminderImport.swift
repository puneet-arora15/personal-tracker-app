import Foundation

/// The lists in Apple Reminders that are imported. No other list is read.
public enum ImportList: Sendable {
    case toDo, groceries

    /// Siri and people write these names differently: "To-Do", "Todo", "Grocery list".
    public init?(title: String) {
        guard !title.contains(where: \.isNumber) else { return nil }
        switch title.lowercased().filter(\.isLetter) {
        case "todo", "todolist": self = .toDo
        case "grocery", "groceries", "grocerylist", "grocerieslist": self = .groceries
        default: return nil
        }
    }

    public var name: String { self == .toDo ? "To Do" : "Groceries" }
}

/// An open reminder from one of those lists, ready to become a to-do.
public struct ImportableReminder: Hashable, Sendable {
    public var list: ImportList
    /// The id shared between the user's devices, or this phone's own id when there is no shared one.
    public var key: String
    /// This phone's id. Also remembered, in case the shared id only appears after the first sync.
    public var localID: String
    public var title: String
    public var notes: String
    public var due: String?
    public var dueTime: String?
    public var priority: String
    /// When the reminder has done its job and may be removed: straight away without a date, otherwise once its
    /// time (or its whole day) has passed, because removing it would silence its alert.
    public var removableFrom: Date

    /// `priority` is the Reminders scale: 1–4 high, 5 medium, 6–9 low, 0 none. `alarms` are the ones set for a fixed time.
    /// `keep` is for a reminder that must never be removed: one that repeats, or alerts at a place.
    public init(list: ImportList = .toDo, sharedID: String?, localID: String, title: String, notes: String = "", due: DateComponents? = nil,
                priority: Int = 0, alarms: [Date] = [], keep: Bool = false, calendar: Calendar = .current) {
        self.list = list
        key = sharedID.flatMap { $0.isEmpty ? nil : $0 } ?? localID
        self.localID = localID
        self.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.notes = notes
        (self.due, dueTime) = Self.wallClock(due, calendar: calendar)
        switch priority {
        case 1...4: self.priority = "high"
        case 6...9: self.priority = "low"
        default: self.priority = "normal"
        }
        var last = alarms.max() ?? .distantPast
        if let day = self.due {
            last = max(last, DateKey.instant(day, minutes: dueTime.flatMap { TimeOfDay($0)?.minutes } ?? 1440, calendar: calendar))
        } else if due != nil {
            last = .distantFuture   // a date that can't be read
        }
        removableFrom = keep ? .distantFuture : last
    }

    private static func wallClock(_ due: DateComponents?, calendar: Calendar) -> (String?, String?) {
        guard var c = due, c.year != nil, c.month != nil, c.day != nil else { return (nil, nil) }
        let timed = c.hour != nil
        // An all-day reminder is a calendar day, whatever time zone it was made in.
        if !timed { c.timeZone = nil }
        c.calendar = nil
        guard let date = calendar.date(from: c) else { return (nil, nil) }
        let t = calendar.dateComponents([.hour, .minute], from: date)
        return (DateKey.string(from: date, calendar: calendar),
                timed ? TimeOfDay(minutes: (t.hour ?? 0) * 60 + (t.minute ?? 0)).hhmm : nil)
    }
}

/// Moves reminders to the server's to-do list.
public enum ReminderImport {
    /// The server feature this needs: it adds each key only once, so repeating a request is safe.
    public static let capability = "todo-import"

    public struct Outcome {
        /// Ids to pass as `sent` next time.
        public var sent: Set<String>
        /// The first thing that went wrong. Whatever was not added is tried again next time.
        public var error: Error?
    }

    /// Adds every reminder not in `sent`. One only counts as sent once the server has confirmed it.
    public static func run(_ reminders: [ImportableReminder], sent: Set<String>, api: TrackerAPI) async -> Outcome {
        var out = Outcome(sent: sent.intersection(reminders.flatMap { [$0.key, $0.localID] }), error: nil)
        var groceries: Int?
        for r in reminders where !r.title.isEmpty {
            if out.sent.isDisjoint(with: [r.key, r.localID]) {
                do {
                    if r.list == .groceries, groceries == nil { groceries = try await groceriesSection(api) }
                    try await api.importTodo(r, sectionId: r.list == .groceries ? groceries : nil)
                } catch {
                    if out.error == nil { out.error = error }
                    // A refused reminder must not hold up the others; anything else would fail for them too.
                    if case APIError.server(_, let status) = error, (400..<500).contains(status), status != 401 { continue }
                    return out
                }
            }
            out.sent.formUnion([r.key, r.localID])
        }
        return out
    }

    /// The reminders that are safe to remove from Reminders after `run`. None while anything is still waiting to be
    /// added: removing a reminder may take its subtasks with it, and iOS doesn't say which reminders those are.
    public static func removable(_ reminders: [ImportableReminder], after outcome: Outcome, now: Date) -> [ImportableReminder] {
        guard outcome.error == nil else { return [] }
        return reminders.filter { !outcome.sent.isDisjoint(with: [$0.key, $0.localID]) && $0.removableFrom <= now }
    }

    /// The to-do section groceries go in, made when there isn't one.
    private static func groceriesSection(_ api: TrackerAPI) async throws -> Int {
        if let s = try await api.todoSections().first(where: { ImportList(title: $0.name) == .groceries }) { return s.id }
        return try await api.addTodoSection(name: ImportList.groceries.name).id
    }
}
