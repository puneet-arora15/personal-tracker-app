import Foundation

public enum ScheduleError: Error, Equatable, LocalizedError {
    case missing(String)
    case invalidTime(String)
    case blockNotFound(Int)
    case timeTaken(String)      // another block already starts then
    case protectedBlock(String) // sleep bookends can't be removed
    case endBeforeStart

    public var errorDescription: String? {
        switch self {
        case .missing(let f): return "Missing \(f)"
        case .invalidTime(let t): return "“\(t)” is not a valid time"
        case .blockNotFound(let id): return "Block \(id) was not found on that day"
        case .timeTaken(let title): return "\(title) already starts at that time"
        case .protectedBlock(let title): return "\(title) can't be removed"
        case .endBeforeStart: return "A block must end after it starts"
        }
    }
}

public struct BlockWrite: Equatable, Sendable {
    public var time: String?
    public var endTime: String?
    public var label: String?
    public var title: String?
    public var emoji: String?
    public var note: String?
    public var items: [Item]?
    public var tags: [Tag]?
    public init(time: String? = nil, endTime: String? = nil, label: String? = nil, title: String? = nil, emoji: String? = nil,
                note: String? = nil, items: [Item]? = nil, tags: [Tag]? = nil) {
        self.time = time; self.endTime = endTime; self.label = label; self.title = title; self.emoji = emoji
        self.note = note; self.items = items; self.tags = tags
    }
    public var isEmpty: Bool { self == BlockWrite() }
}

public enum ScheduleRef: Hashable, Sendable {
    case server(Int)
    case created(String)
}

public enum ScheduleStep: Equatable, Sendable {
    case delete(id: Int)
    case create(date: String, key: String, BlockWrite)
    case update(id: Int, BlockWrite)
    case reorder([ScheduleRef])
}

/// Turns one chat/manual operation into the exact server writes needed. Pure, so it is easy to test:
/// apply the op to the day's blocks, re-sort by time, recompute each affected block's end and label,
/// then diff against what the server has.
public enum ScheduleEditor {
    private struct Work {
        var block: Block
        var ref: ScheduleRef
        var original: Block?
        var touched: Bool
    }

    public static func steps(for op: PlanOp, blocks current: [Block], newItemID: () -> String = { "x" + UUID().uuidString.prefix(8).lowercased() }) throws -> [ScheduleStep] {
        guard let date = op.date else { throw ScheduleError.missing("date") }
        var work: [Work] = ScheduleMath.sorted(current).map { b in
            Work(block: b, ref: b.serverID.map(ScheduleRef.server) ?? .created(b.id), original: b, touched: false)
        }
        let oldEnds = Dictionary(uniqueKeysWithValues: zip(work.map(\.block.id), ScheduleMath.endMinutes(work.map(\.block))))

        func requireTime(_ s: String?, _ name: String) throws -> TimeOfDay {
            guard let s else { throw ScheduleError.missing(name) }
            guard let t = TimeOfDay(s) else { throw ScheduleError.invalidTime(s) }
            return t
        }
        func ensureFree(_ t: TimeOfDay, except id: Int? = nil) throws {
            if let clash = work.first(where: { $0.block.isScheduled && $0.block.start == t && $0.block.serverID != id }) {
                throw ScheduleError.timeTaken(clash.block.title)
            }
        }

        switch op.op {
        case .addBlock:
            let start = try requireTime(op.time, "time")
            guard let title = op.title, !title.isEmpty else { throw ScheduleError.missing("title") }
            try ensureFree(start)
            var endText: String?
            if let e = op.endTime {
                let end = try requireTime(e, "endTime")
                guard end > start else { throw ScheduleError.endBeforeStart }
                endText = end.hhmm
            }
            let key = "new-\(start.hhmm)"
            let items = (op.items ?? []).map { $0.id.isEmpty ? Item(id: newItemID(), label: $0.label, type: $0.type, macro: $0.macro, readonly: $0.readonly) : $0 }
            let block = Block(time: start.hhmm, endTime: endText, title: title, emoji: op.emoji ?? "", note: op.note ?? "", items: items)
            work.append(Work(block: block, ref: .created(key), original: nil, touched: true))

            // Dropped inside another block (e.g. a call at 3pm during Work): resume that block afterwards.
            if let endText, let end = TimeOfDay(endText), op.resume != false {
                let sortedNow = ScheduleMath.sorted(current)
                let ends = ScheduleMath.endMinutes(sortedNow)
                let host = zip(sortedNow, ends).first { b, e in
                    !b.isBookend && !b.isGym && b.start < start && e > end.minutes
                }
                if let (host, _) = host, !work.contains(where: { $0.block.start == end }) {
                    let cont = Block(time: end.hhmm, title: host.title + " (cont.)", emoji: host.emoji, isBlock: host.isBlock)
                    work.append(Work(block: cont, ref: .created("cont-\(end.hhmm)"), original: nil, touched: true))
                }
            }

        case .updateBlock:
            guard let id = op.blockId, let i = work.firstIndex(where: { $0.block.serverID == id }) else {
                throw ScheduleError.blockNotFound(op.blockId ?? -1)
            }
            var b = work[i].block
            if let t = op.time {
                let start = try requireTime(t, "time")
                try ensureFree(start, except: id)
                if start != b.start, op.endTime == nil, let old = oldEnds[b.id] {
                    // Moving a block keeps its length.
                    b.endTime = TimeOfDay(minutes: min(1440, start.minutes + max(0, old - b.start.minutes))).hhmm
                }
                b.time = start.hhmm
            }
            if let e = op.endTime { b.endTime = e.isEmpty ? nil : try requireTime(e, "endTime").hhmm }
            if let end = b.explicitEnd, end <= b.start { throw ScheduleError.endBeforeStart }
            if let v = op.title { b.title = v }
            if let v = op.emoji { b.emoji = v }
            if let v = op.note { b.note = v }
            if let v = op.items { b.items = v }
            work[i].block = b
            work[i].touched = true

        case .deleteBlock:
            guard let id = op.blockId, let i = work.firstIndex(where: { $0.block.serverID == id }) else {
                throw ScheduleError.blockNotFound(op.blockId ?? -1)
            }
            if !work[i].block.isScheduled { throw ScheduleError.protectedBlock(work[i].block.title) }
            work.remove(at: i)

        default:
            return []   // regenerate_day and to-do ops are not block edits
        }

        // Re-sort (stable) and recompute ends.
        let sortedWork = work.enumerated().sorted { a, b in
            a.element.block.start == b.element.block.start ? a.offset < b.offset : a.element.block.start < b.element.block.start
        }.map(\.element)
        let newEnds = ScheduleMath.endMinutes(sortedWork.map(\.block))

        var steps: [ScheduleStep] = []
        let survivors = Set(sortedWork.compactMap { w -> Int? in if case .server(let id) = w.ref { return id } else { return nil } })
        for b in current { if let id = b.serverID, !survivors.contains(id) { steps.append(.delete(id: id)) } }

        var updates: [ScheduleStep] = []
        for (i, w) in sortedWork.enumerated() {
            var b = w.block
            let end = TimeOfDay(minutes: newEnds[i])
            let endMoved = oldEnds[b.id].map { $0 != newEnds[i] } ?? true
            let startMoved = w.original.map { $0.time != b.time } ?? true
            if b.isScheduled && (w.touched || endMoved || startMoved) {
                b.label = TimeOfDay.label(from: b.start, to: end)
            }
            switch w.ref {
            case .created(let key) where w.original == nil:
                steps.append(.create(date: date, key: key, BlockWrite(time: b.time, endTime: b.endTime, label: b.label, title: b.title,
                                                                  emoji: b.emoji, note: b.note, items: b.items, tags: b.tags)))
            case .server(let id):
                guard let o = w.original else { continue }
                var patch = BlockWrite()
                if b.time != o.time { patch.time = b.time }
                if b.endTime != o.endTime { patch.endTime = b.endTime ?? "" }
                if b.label != o.label { patch.label = b.label }
                if b.title != o.title { patch.title = b.title }
                if b.emoji != o.emoji { patch.emoji = b.emoji }
                if b.note != o.note { patch.note = b.note }
                if b.items != o.items { patch.items = b.items }
                if !patch.isEmpty { updates.append(.update(id: id, patch)) }
            default: break
            }
        }
        steps += updates

        let order = sortedWork.map(\.ref)
        let originalOrder = ScheduleMath.sorted(current).compactMap { $0.serverID.map(ScheduleRef.server) }.filter(order.contains)
        let hasCreates = order.contains { if case .created = $0 { return true } else { return false } }
        if hasCreates || order != originalOrder { steps.append(.reorder(order)) }
        return steps
    }

}
