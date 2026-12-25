import Foundation

/// One change to the plan. Chat proposes a list of these; applying them edits the schedule and to-dos.
/// The same shape is used on the wire (`/api/plan/chat` returns them, `/api/plan/apply` accepts them).
public struct PlanOp: Codable, Hashable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case addBlock = "add_block", updateBlock = "update_block", deleteBlock = "delete_block", regenerateDay = "regenerate_day"
        case addTodo = "add_todo", updateTodo = "update_todo", completeTodo = "complete_todo", deleteTodo = "delete_todo"
        case addExercise = "add_exercise", updateExercise = "update_exercise", removeExercise = "remove_exercise"
        case addWeekly = "add_weekly_block", updateWeekly = "update_weekly_block", removeWeekly = "remove_weekly_block", resetWeekly = "reset_weekly_days"
        case setSleep = "set_sleep", setWeeklySleep = "set_weekly_sleep"
        case addRule = "add_rule", updateRule = "update_rule", deleteRule = "delete_rule"
    }

    /// A block's new times, as part of a bedtime or wake-up change.
    public struct BlockTime: Codable, Hashable, Sendable {
        public var blockId: Int?
        public var blockKey: String?       // names the block in the repeating week, or on a day that isn't saved yet
        public var time: String
        public var endTime: String
        public init(blockId: Int? = nil, blockKey: String? = nil, time: String, endTime: String) {
            self.blockId = blockId; self.blockKey = blockKey; self.time = time; self.endTime = endTime
        }
    }

    public var id = UUID()
    public var op: Kind
    public var summary: String?            // human sentence, written by the server
    public var date: String?               // every block op (and regenerate_day) names its day
    public var blockId: Int?
    public var todoId: Int?
    public var time: String?               // "HH:MM" start
    public var endTime: String?
    public var title: String?
    public var emoji: String?
    public var note: String?
    public var items: [Item]?
    public var due: String?                // "" clears the date on update_todo
    public var dueTime: String?
    public var priority: String?
    public var done: Bool?
    public var sectionId: Int?             // to-do ops; TodoSection.none takes it out of its section
    /// add_block inside another block: also create a "<title> (cont.)" block that resumes afterwards. Default true.
    public var resume: Bool?
    // Gym plan ops. `title` is the exercise name; `position` is only sent back by the server's undo list.
    public var gymKey: String?
    public var exerciseId: String?
    public var sets: Int?
    public var reps: Int?
    public var weight: Double?
    public var unit: String?
    public var position: Int?
    // Repeating week ops: which weekdays ("mon"…"sun") and which block of the week.
    public var days: [String]?
    public var blockKey: String?
    // Bedtime and wake-up ops, with the blocks that move to fit.
    public var wakeTime: String?
    public var bedtime: String?
    public var blocks: [BlockTime]?
    // Planning rule ops.
    public var ruleId: Int?
    public var text: String?

    enum CodingKeys: String, CodingKey {
        case op, summary, date, blockId, todoId, time, endTime, title, emoji, note, items, due, dueTime, priority, done, sectionId, resume
        case gymKey, exerciseId, sets, reps, weight, unit, position, days, blockKey, wakeTime, bedtime, blocks, ruleId, text
    }

    public init(_ op: Kind, summary: String? = nil, date: String? = nil, blockId: Int? = nil, todoId: Int? = nil,
                time: String? = nil, endTime: String? = nil, title: String? = nil, emoji: String? = nil, note: String? = nil,
                items: [Item]? = nil, due: String? = nil, dueTime: String? = nil, priority: String? = nil, done: Bool? = nil, sectionId: Int? = nil, resume: Bool? = nil,
                gymKey: String? = nil, exerciseId: String? = nil, sets: Int? = nil, reps: Int? = nil, weight: Double? = nil, unit: String? = nil,
                days: [String]? = nil, blockKey: String? = nil, wakeTime: String? = nil, bedtime: String? = nil, blocks: [BlockTime]? = nil,
                ruleId: Int? = nil, text: String? = nil) {
        self.op = op; self.summary = summary; self.date = date; self.blockId = blockId; self.todoId = todoId
        self.time = time; self.endTime = endTime; self.title = title; self.emoji = emoji; self.note = note
        self.items = items; self.due = due; self.dueTime = dueTime; self.priority = priority; self.done = done; self.sectionId = sectionId; self.resume = resume
        self.gymKey = gymKey; self.exerciseId = exerciseId; self.sets = sets; self.reps = reps; self.weight = weight; self.unit = unit
        self.days = days; self.blockKey = blockKey; self.wakeTime = wakeTime; self.bedtime = bedtime; self.blocks = blocks
        self.ruleId = ruleId; self.text = text
    }

    public var touchesSchedule: Bool {
        switch op { case .addBlock, .updateBlock, .deleteBlock, .regenerateDay, .setSleep: return true; default: return false }
    }

    public var touchesGymPlan: Bool {
        switch op { case .addExercise, .updateExercise, .removeExercise: return true; default: return false }
    }

    /// Changes every coming week, so any loaded day may be out of date afterwards.
    public var touchesWeek: Bool {
        switch op { case .addWeekly, .updateWeekly, .removeWeekly, .resetWeekly, .setWeeklySleep: return true; default: return false }
    }

    public var touchesRules: Bool {
        switch op { case .addRule, .updateRule, .deleteRule: return true; default: return false }
    }

    public var touchesTodos: Bool { !touchesSchedule && !touchesGymPlan && !touchesWeek && !touchesRules }

    /// The server's summary if it sent one, otherwise a sentence built from the fields.
    public func describe(blocks: [Block] = [], todos: [Todo] = []) -> String {
        if let s = summary, !s.isEmpty { return s }
        func t(_ s: String?) -> String { s.flatMap(TimeOfDay.init)?.display ?? (s ?? "?") }
        let block = blockId.flatMap { id in blocks.first { $0.serverID == id } }
        let weekdays = (days ?? []).map(\.capitalized).joined(separator: ", ")
        let todo = todoId.flatMap { id in todos.first { $0.id == id } }
        switch op {
        case .addBlock:
            let span = endTime.map { "\(t(time))–\(t($0))" } ?? "at \(t(time))"
            return "Add \(title ?? "block") \(span)"
        case .updateBlock:
            var parts: [String] = []
            if let time { parts.append("start \(t(time))") }
            if let endTime { parts.append("end \(t(endTime))") }
            if let title { parts.append("rename to \(title)") }
            if note != nil { parts.append("update note") }
            if items != nil { parts.append("change items") }
            return "Change \(block?.title ?? "block"): " + (parts.isEmpty ? "edit" : parts.joined(separator: ", "))
        case .deleteBlock: return "Remove \(block?.title ?? "block")"
        case .regenerateDay: return "Reset \(date ?? "the day") to the template"
        case .addTodo: return "Add to-do “\(title ?? "")”" + (due.map { " (due \($0))" } ?? "")
        case .updateTodo: return "Update to-do “\(todo?.title ?? title ?? "")”"
        case .completeTodo: return "Complete “\(todo?.title ?? "to-do")”"
        case .deleteTodo: return "Delete “\(todo?.title ?? "to-do")”"
        case .addExercise: return "Add \(title ?? "exercise") to \(gymKey ?? "the gym plan")"
        case .updateExercise: return "Change \(title ?? "an exercise") in \(gymKey ?? "the gym plan")"
        case .addWeekly: return "Every \(weekdays): add \(title ?? "block")"
        case .updateWeekly: return "Every \(weekdays): change \(blockKey ?? "a block")"
        case .removeWeekly: return "Every \(weekdays): remove \(blockKey ?? "a block")"
        case .resetWeekly: return "Every \(weekdays): go back to the original plan"
        case .setSleep, .setWeeklySleep:
            let times = [wakeTime.map { "wake up at \(t($0))" }, bedtime.map { "in bed by \(t($0))" }].compactMap { $0 }.joined(separator: ", ")
            return (op == .setWeeklySleep ? "Every \(weekdays): " : "Sleep: ") + times
        case .addRule: return "Remember rule: \(text ?? "")"
        case .updateRule: return "Change rule to: \(text ?? "")"
        case .deleteRule: return "Forget a rule"
        case .removeExercise: return "Remove an exercise from \(gymKey ?? "the gym plan")"
        }
    }
}

// MARK: - Chat wire types

public struct PlanChatTurn: Codable, Hashable, Sendable {
    public var role: String   // "user" | "assistant"
    public var text: String
    public init(role: String, text: String) { self.role = role; self.text = text }
}

public struct PlanChatRequest: Codable, Sendable {
    public var message: String
    /// A JPEG for Claude to read, for servers with `PlanPhoto.capability`.
    public var photo: Data?
    public var date: String            // the day being looked at
    public var today: String
    public var timezone: String
    public var history: [PlanChatTurn]
    /// The same for every try of one message, so a retry gets the answer the phone missed.
    public var requestId: UUID?
    /// Kinds of op this app can read. The server never proposes one that isn't listed, because an unknown op fails the whole reply.
    public var supports = ["gym-ops", "week-ops", "todo-sections", "sleep-ops", PlanRule.capability]
    public init(message: String, date: String, today: String, timezone: String, history: [PlanChatTurn] = []) {
        self.message = message; self.date = date; self.today = today; self.timezone = timezone; self.history = history
    }
}

public struct PlanChatResponse: Codable, Sendable {
    public var reply: String
    public var ops: [PlanOp]
    public var proposalId: String?
    public init(reply: String, ops: [PlanOp] = [], proposalId: String? = nil) { self.reply = reply; self.ops = ops; self.proposalId = proposalId }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        reply = try c.decodeIfPresent(String.self, forKey: .reply) ?? ""
        ops = try c.decodeIfPresent([PlanOp].self, forKey: .ops) ?? []
        proposalId = try c.decodeIfPresent(String.self, forKey: .proposalId)
    }
    enum CodingKeys: String, CodingKey { case reply, ops, proposalId }
}

public struct PlanApplyRequest: Codable, Sendable {
    public var ops: [PlanOp]
    public var proposalId: String?
    public init(ops: [PlanOp], proposalId: String? = nil) { self.ops = ops; self.proposalId = proposalId }
}

public struct OpResult: Codable, Hashable, Sendable {
    public var index: Int
    public var ok: Bool
    public var error: String?
    public var note: String?   // it worked, but there is something to know (a day that was left unchanged)
    public init(index: Int, ok: Bool, error: String? = nil, note: String? = nil) { self.index = index; self.ok = ok; self.error = error; self.note = note }
}

extension OpResult {
    /// The results when the whole request failed. Without an answer the server may still have made the changes,
    /// so they are never sent again automatically.
    public static func allFailed(_ ops: [PlanOp], _ error: Error) -> [OpResult] {
        let noAnswer = [.timeout, .unreachable, .connectionLost, .unexpectedResponse].contains(error as? APIError)
        let text = error.localizedDescription + (noAnswer ? ". Check whether this was saved before you try again." : "")
        return ops.indices.map { OpResult(index: $0, ok: false, error: text) }
    }
}

public struct PlanApplyResponse: Codable, Sendable {
    public var results: [OpResult]
    public var undo: [PlanOp]?
    public init(results: [OpResult], undo: [PlanOp]? = nil) { self.results = results; self.undo = undo }
    public var failures: [OpResult] { results.filter { !$0.ok } }
}
