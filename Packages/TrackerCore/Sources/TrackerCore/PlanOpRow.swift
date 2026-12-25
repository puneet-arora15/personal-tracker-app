import Foundation

/// One proposed change as the Plan chat shows it. Worked out when the answer arrives and saved with it,
/// because the old time can't be looked up any more once the change is applied.
public struct PlanOpRow: Codable, Hashable, Sendable {
    public var emoji: String
    public var title: String
    /// The time before and after, for a block that only moves or changes length.
    public var old: String?
    public var new: String?
    /// Says what happens when there are no two times to compare.
    public var detail: String?

    public init(emoji: String, title: String, old: String? = nil, new: String? = nil, detail: String? = nil) {
        self.emoji = emoji; self.title = title; self.old = old; self.new = new; self.detail = detail
    }

    /// One row per op, in order. `blocks` gives the blocks of a day as they are now.
    public static func rows(for ops: [PlanOp], blocks: (String) -> [Block], todos: [Todo] = []) -> [PlanOpRow] {
        var touched = Set<Int>()
        return ops.map { op in
            let day = op.date.map(blocks) ?? []
            // A block changed by an earlier op no longer has the time it has now.
            let block = op.blockId.flatMap { id in touched.insert(id).inserted ? day.first { $0.serverID == id } : nil }
            return row(op, block: block) ?? PlanOpRow(emoji: icon(op), title: op.describe(blocks: day, todos: todos))
        }
    }

    /// A row with times or a short detail, or nil when only the full sentence says everything.
    private static func row(_ op: PlanOp, block: Block?) -> PlanOpRow? {
        switch op.op {
        case .addBlock:
            guard let title = op.title, let start = op.time.flatMap(TimeOfDay.init) else { return nil }
            let end = op.endTime.flatMap(TimeOfDay.init)
            return PlanOpRow(emoji: icon(op), title: title, detail: "New · " + (end.map { span(start, $0) } ?? start.display))
        case .updateBlock:
            guard let block, op.title == nil, op.note == nil, op.items == nil, op.emoji == nil else { return nil }
            let oldEnd = block.explicitEnd ?? TimeOfDay.parseLabel(block.label)?.end
            let start = op.time.flatMap(TimeOfDay.init) ?? block.start
            let end = op.endTime.flatMap(TimeOfDay.init)
            let emoji = block.emoji.isEmpty ? icon(op) : block.emoji
            if let end, let oldEnd {
                return PlanOpRow(emoji: emoji, title: block.title, old: span(block.start, oldEnd), new: span(start, end))
            }
            guard end == nil, start != block.start else { return nil }
            return PlanOpRow(emoji: emoji, title: block.title, old: block.start.display, new: start.display)
        case .deleteBlock:
            guard let block else { return nil }
            return PlanOpRow(emoji: block.emoji.isEmpty ? icon(op) : block.emoji, title: block.title, detail: "Removed · was \(block.start.display)")
        default:
            return nil
        }
    }

    /// "3:00–3:30 PM", or "11:30 AM–12:15 PM"
    private static func span(_ a: TimeOfDay, _ b: TimeOfDay) -> String {
        a.isAM == b.isAM ? "\(a.display.dropLast(3))–\(b.display)" : "\(a.display)–\(b.display)"
    }

    private static func icon(_ op: PlanOp) -> String {
        if let emoji = op.emoji, !emoji.isEmpty { return emoji }
        switch op.op {
        case .addBlock, .updateBlock, .deleteBlock, .regenerateDay: return "🗓️"
        case .addTodo, .updateTodo, .completeTodo, .deleteTodo: return "✅"
        case .addExercise, .updateExercise, .removeExercise: return "🏋️"
        case .addWeekly, .updateWeekly, .removeWeekly, .resetWeekly: return "🔁"
        case .setSleep, .setWeeklySleep: return "😴"
        case .addRule, .updateRule, .deleteRule: return "📌"
        }
    }
}
