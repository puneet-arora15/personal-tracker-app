import Foundation

/// One of the user's own planning rules, in plain words. The server gives all of them to the planning chat.
public struct PlanRule: Codable, Hashable, Identifiable, Sendable {
    public static let capability = "plan-rules"
    public static let maxLength = 300

    public var id: Int
    public var text: String
    public init(id: Int, text: String) { self.id = id; self.text = text }

    /// What to save for typed text: one line, trimmed. Nil when there is nothing to save or it is too long.
    public static func clean(_ typed: String) -> String? {
        let text = typed.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return text.isEmpty || text.count > maxLength ? nil : text
    }
}
