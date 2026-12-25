import Foundation

/// One message in the Plan chat, as kept on the phone.
public struct PlanChatMessage: Codable, Hashable, Identifiable, Sendable {
    public enum Role: String, Codable, Sendable { case user, assistant, notice }
    /// What happened to the changes Claude proposed.
    public enum Outcome: Codable, Hashable, Sendable {
        case pending, applying, applied([OpResult]), dismissed
        /// The app was closed before they were applied. The day may have changed since, so they can't be applied any more.
        case expired
        /// The app was closed while they were being applied, so nobody knows whether the server saved them.
        case unknown
    }

    /// For a user message this is also the request id, so asking again picks up an answer the phone missed.
    public var id = UUID()
    public var role: Role
    public var text: String
    public var sentAt: Date
    /// User messages: the day being planned.
    public var date: String?
    /// User messages: a photo went with it. The photo itself is not kept.
    public var hadPhoto = false
    /// User messages: no answer yet.
    public var waiting = false
    /// User messages: why no answer came.
    public var failure: String?
    public var ops: [PlanOp] = []
    /// What to show for each of `ops`.
    public var rows: [PlanOpRow] = []
    public var proposalId: String?
    public var outcome = Outcome.pending
}

/// The Plan chat's messages. Kept on the phone until the user clears the chat or signs out.
public struct PlanChatHistory: Codable, Hashable, Sendable {
    static let maxMessages = 200
    /// The server reads no more than this many.
    static let contextTurns = 8
    /// Older messages are not sent to Claude: "tomorrow" in them means another day.
    static let contextAge: TimeInterval = 6 * 3600

    public private(set) var messages: [PlanChatMessage] = []
    public init() {}

    /// The message Claude is answering.
    public var waiting: PlanChatMessage? { messages.last { $0.waiting } }

    // MARK: asking

    public mutating func send(_ text: String, date: String, hasPhoto: Bool = false, now: Date = Date()) -> PlanChatMessage {
        let m = PlanChatMessage(role: .user, text: text, sentAt: now, date: date, hadPhoto: hasPhoto, waiting: true)
        append(m)
        return m
    }

    /// Moves a message that got no answer to the end, ready to be sent again. Nil if it isn't one.
    public mutating func retry(_ id: UUID, today: String, now: Date = Date()) -> PlanChatMessage? {
        guard let i = index(id), messages[i].failure != nil else { return nil }
        var m = messages.remove(at: i)
        m.failure = nil
        m.waiting = true
        m.sentAt = now
        m.date = max(m.date ?? today, today)
        append(m)
        return m
    }

    /// The conversation so far, to send along with message `id`.
    public func context(for id: UUID, now: Date = Date()) -> [PlanChatTurn] {
        messages.prefix { $0.id != id }
            .filter { $0.role != .notice && $0.failure == nil && now.timeIntervalSince($0.sentAt) < Self.contextAge }
            .suffix(Self.contextTurns)
            .map { PlanChatTurn(role: $0.role.rawValue, text: $0.text) }
    }

    /// Adds Claude's answer, unless the chat was cleared while waiting for it.
    public mutating func answer(_ id: UUID, with r: PlanChatResponse, rows: [PlanOpRow]? = nil, now: Date = Date()) {
        guard let i = index(id) else { return }
        messages[i].waiting = false
        append(PlanChatMessage(role: .assistant, text: r.reply, sentAt: now, ops: r.ops,
                               rows: rows ?? PlanOpRow.rows(for: r.ops, blocks: { _ in [] }), proposalId: r.proposalId))
    }

    public mutating func fail(_ id: UUID, _ reason: String) {
        guard let i = index(id) else { return }
        messages[i].waiting = false
        messages[i].failure = reason
    }

    public mutating func note(_ text: String, now: Date = Date()) {
        append(PlanChatMessage(role: .notice, text: text, sentAt: now))
    }

    // MARK: proposals

    /// Returns the proposal to apply, once: a second tap, or a proposal that is no longer open, gets nil.
    public mutating func beginApplying(_ id: UUID) -> PlanChatMessage? {
        guard let i = index(id), messages[i].outcome == .pending, !messages[i].ops.isEmpty else { return nil }
        messages[i].outcome = .applying
        return messages[i]
    }

    public mutating func finishApplying(_ id: UUID, _ results: [OpResult]) {
        if let i = index(id) { messages[i].outcome = .applied(results) }
    }

    public mutating func dismiss(_ id: UUID) {
        if let i = index(id), messages[i].outcome == .pending { messages[i].outcome = .dismissed }
    }

    // MARK: reading

    /// One line for changes that were applied or dismissed, such as "Gym and 2 more".
    public static func shortList(_ rows: [PlanOpRow]) -> String {
        guard let first = rows.first else { return "" }
        return first.title + (rows.count > 1 ? " and \(rows.count - 1) more" : "")
    }

    /// Whether message `index` is the first of its day.
    public func startsDay(at index: Int, calendar: Calendar = .current) -> Bool {
        guard messages.indices.contains(index) else { return false }   // a row can be drawn once more after the chat is cleared
        return index == 0 || !calendar.isDate(messages[index].sentAt, inSameDayAs: messages[index - 1].sentAt)
    }

    // MARK: keeping

    /// The saved chat. Proposals still open when the app closed are marked as ended; a message still waiting stays so,
    /// because the server may have its answer.
    public static func load(from file: URL) -> PlanChatHistory {
        guard let data = try? Data(contentsOf: file), var h = try? JSONDecoder().decode(PlanChatHistory.self, from: data) else { return PlanChatHistory() }
        for i in h.messages.indices {
            switch h.messages[i].outcome {
            case .pending: h.messages[i].outcome = .expired
            case .applying: h.messages[i].outcome = .unknown
            default: break
            }
        }
        return h
    }

    public func save(to file: URL) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(self).write(to: file, options: .atomic)
    }

    private func index(_ id: UUID) -> Int? { messages.firstIndex { $0.id == id } }

    private mutating func append(_ m: PlanChatMessage) {
        messages.append(m)
        messages.removeFirst(max(0, messages.count - Self.maxMessages))
    }
}
