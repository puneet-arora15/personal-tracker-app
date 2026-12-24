import Foundation

/// Applies plan operations through the server's existing endpoints. Used when the server has no
/// `/api/plan/apply` yet, and for edits made by hand in the app.
public struct PlanApplier: Sendable {
    public let api: TrackerAPI
    public init(api: TrackerAPI) { self.api = api }

    /// Runs each op in order; a failed op doesn't stop the rest. Returns one result per op.
    public func apply(_ ops: [PlanOp]) async -> [OpResult] {
        var results: [OpResult] = []
        for (i, op) in ops.enumerated() {
            do {
                try await apply(op)
                results.append(OpResult(index: i, ok: true))
            } catch {
                results.append(OpResult(index: i, ok: false, error: error.localizedDescription))
            }
        }
        return results
    }

    func apply(_ op: PlanOp) async throws {
        switch op.op {
        case .addBlock, .updateBlock, .deleteBlock:
            guard let date = op.date else { throw ScheduleError.missing("date") }
            let blocks = try await api.schedule(date: date)
            try await run(try ScheduleEditor.steps(for: op, blocks: blocks))
        case .regenerateDay:
            guard let date = op.date else { throw ScheduleError.missing("date") }
            _ = try await api.regenerate(date: date)
        case .addTodo:
            guard let title = op.title, !title.isEmpty else { throw ScheduleError.missing("title") }
            try await api.addTodo(title: title, due: op.due, dueTime: op.dueTime, priority: op.priority ?? "normal", sectionId: op.sectionId, source: "chat")
        case .updateTodo:
            guard let id = op.todoId else { throw ScheduleError.missing("todoId") }
            try await api.updateTodo(id: id, title: op.title, due: op.due, dueTime: op.dueTime, priority: op.priority, done: op.done, sectionId: op.sectionId)
        case .completeTodo:
            guard let id = op.todoId else { throw ScheduleError.missing("todoId") }
            try await api.updateTodo(id: id, done: true)
        case .deleteTodo:
            guard let id = op.todoId else { throw ScheduleError.missing("todoId") }
            try await api.deleteTodo(id: id)
        case .addExercise, .updateExercise, .removeExercise, .addWeekly, .updateWeekly, .removeWeekly, .resetWeekly:
            throw APIError.notSupported   // only the server's /plan/apply can do these
        }
    }

    func run(_ steps: [ScheduleStep]) async throws {
        var created: [String: Int] = [:]
        for step in steps {
            switch step {
            case .delete(let id): try await api.deleteBlock(id: id)
            case .create(let date, let key, let write):
                let block = try await api.createBlock(date: date, write)
                if let id = block.serverID { created[key] = id }
            case .update(let id, let write): try await api.updateBlock(id: id, write)
            case .reorder(let refs):
                let ids = refs.compactMap { ref -> Int? in
                    switch ref { case .server(let id): return id; case .created(let key): return created[key] }
                }
                try await api.reorder(ids: ids)
            }
        }
    }
}
