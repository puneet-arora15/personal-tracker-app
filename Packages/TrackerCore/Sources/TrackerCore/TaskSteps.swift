import Foundation

/// One small step of a task. The server keeps the steps as a list, in order, and replaces it as a whole.
public struct TodoStep: Codable, Hashable, Sendable {
    /// In `capabilities` when the server saves steps.
    public static let capability = "todo-steps"
    /// In `capabilities` when Claude can suggest steps.
    public static let suggestCapability = "step-suggestions"
    // The server refuses more than these.
    public static let maxCount = 12
    public static let maxTitleLength = 120
    public static let maxMinutes = 240

    public var title: String
    public var minutes: Int?      // nil = not estimated
    public var done: Bool

    public init(title: String, minutes: Int? = nil, done: Bool = false) { self.title = title; self.minutes = minutes; self.done = done }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = try c.decode(String.self, forKey: .title)
        minutes = try c.decodeIfPresent(Int.self, forKey: .minutes)
        done = try c.decodeIfPresent(Bool.self, forKey: .done) ?? false
    }
    enum CodingKeys: String, CodingKey { case title, minutes, done }

    /// What may be sent to the server: no blank steps, nothing over its limits.
    public static func cleaned(_ steps: [TodoStep]) -> [TodoStep] {
        let kept = steps.compactMap { s -> TodoStep? in
            let title = String(s.title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxTitleLength))
            guard !title.isEmpty else { return nil }
            return TodoStep(title: title, minutes: s.minutes.map { min(max($0, 1), maxMinutes) }, done: s.done)
        }
        return Array(kept.prefix(maxCount))
    }
}

extension Todo {
    /// The first step still to do; nil without steps, or when all are ticked.
    public var nextStepIndex: Int? { steps.firstIndex { !$0.done } }
    public var nextStep: TodoStep? { nextStepIndex.map { steps[$0] } }

    /// "1 of 4 · Next: Find the form (8 min)"; nil without steps.
    public var stepsLine: String? {
        guard !steps.isEmpty else { return nil }
        let count = "\(steps.filter(\.done).count) of \(steps.count)"
        guard let next = nextStep else { return "\(count) steps done" }
        return "\(count) · Next: \(next.title)" + (next.minutes.map { " (\($0) min)" } ?? "")
    }

    /// The task after finishing its next step. The task itself is done with its last step, or straight away without steps.
    public func finishingNextStep() -> Todo {
        var t = self
        if let i = nextStepIndex { t.steps[i].done = true }
        t.done = t.nextStepIndex == nil
        return t
    }
}
