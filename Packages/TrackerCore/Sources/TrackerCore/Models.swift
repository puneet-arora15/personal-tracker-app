import Foundation

// MARK: - Schedule

public struct Item: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var label: String
    public var type: String        // meal | task | supp | water
    public var macro: String?
    public var readonly: Bool?

    public init(id: String, label: String, type: String = "task", macro: String? = nil, readonly: Bool? = nil) {
        self.id = id; self.label = label; self.type = type; self.macro = macro; self.readonly = readonly
    }

    public var isReadonly: Bool { readonly ?? false }
    public var isWater: Bool { type == "water" }

    /// Water items carry their volume in `macro`, e.g. "500ml".
    public var waterMl: Int {
        Int((macro ?? "").prefix { $0.isNumber }) ?? 0
    }
}

public struct Tag: Codable, Hashable, Sendable {
    public var t: String   // supp | water | remind | prep
    public var tx: String
    public init(t: String, tx: String) { self.t = t; self.tx = tx }
}

/// One card on a day's timeline.
public struct Block: Codable, Hashable, Identifiable, Sendable {
    public var serverID: Int?
    public var time: String
    public var endTime: String?       // optional; when absent a block runs until the next one starts
    public var label: String
    public var title: String
    public var emoji: String
    public var note: String
    public var isGym: Bool
    public var gymKey: String
    public var isBookend: Bool
    public var isBlock: Bool
    public var items: [Item]
    public var tags: [Tag]

    public init(serverID: Int? = nil, time: String, endTime: String? = nil, label: String = "", title: String, emoji: String = "",
                note: String = "", isGym: Bool = false, gymKey: String = "", isBookend: Bool = false, isBlock: Bool = false,
                items: [Item] = [], tags: [Tag] = []) {
        self.serverID = serverID; self.time = time; self.endTime = endTime; self.label = label; self.title = title
        self.emoji = emoji; self.note = note; self.isGym = isGym; self.gymKey = gymKey; self.isBookend = isBookend
        self.isBlock = isBlock; self.items = items; self.tags = tags
    }

    enum CodingKeys: String, CodingKey {
        case serverID = "id", time, endTime, label, title, emoji, note, isGym, gymKey, isBookend, isBlock, items, tags
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        serverID = try c.decodeIfPresent(Int.self, forKey: .serverID)
        time = try c.decode(String.self, forKey: .time)
        endTime = try c.decodeIfPresent(String.self, forKey: .endTime)
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? ""
        title = try c.decode(String.self, forKey: .title)
        emoji = try c.decodeIfPresent(String.self, forKey: .emoji) ?? ""
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        isGym = try c.decodeIfPresent(Bool.self, forKey: .isGym) ?? false
        gymKey = try c.decodeIfPresent(String.self, forKey: .gymKey) ?? ""
        isBookend = try c.decodeIfPresent(Bool.self, forKey: .isBookend) ?? false
        isBlock = try c.decodeIfPresent(Bool.self, forKey: .isBlock) ?? false
        items = try c.decodeIfPresent([Item].self, forKey: .items) ?? []
        tags = try c.decodeIfPresent([Tag].self, forKey: .tags) ?? []
    }

    /// Stable identity for lists (server id when known).
    public var id: String { serverID.map(String.init) ?? "new-\(time)-\(title)" }
    public var start: TimeOfDay { TimeOfDay(time) ?? TimeOfDay(minutes: 0) }
    public var explicitEnd: TimeOfDay? { endTime.flatMap(TimeOfDay.init) }
    public var actionableItems: [Item] { items.filter { !$0.isReadonly } }
    /// The closing "Sleep" block starts at 24:00; it is part of the day's list but never "now".
    public var isMidnightClose: Bool { start.minutes >= 1440 }
    /// A block that belongs on the live timeline (not the sleep bookends).
    public var isScheduled: Bool { !isBookend && !isMidnightClose }
    public var displayTitle: String { emoji.isEmpty ? title : "\(emoji) \(title)" }
}

public struct CheckState: Codable, Hashable, Sendable {
    public var done: Bool
    public var timestamp: String
    public init(done: Bool, timestamp: String = "") { self.done = done; self.timestamp = timestamp }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        done = try c.decodeIfPresent(Bool.self, forKey: .done) ?? true
        timestamp = try c.decodeIfPresent(String.self, forKey: .timestamp) ?? ""
    }
    enum CodingKeys: String, CodingKey { case done, timestamp }
}

// MARK: - Gym

public struct Exercise: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var sets: Int
    public var reps: Int
    public var weight: Double
    public var unit: String
}

public struct Cardio: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var target: String
    public var unit: String
    public var defaultVal: Double
}

public struct GymPlan: Codable, Hashable, Sendable {
    public var title: String
    public var note: String
    public var exercises: [Exercise]
    public var cardio: Cardio?
    public var cardio2: Cardio?

    public var allCardio: [Cardio] { [cardio, cardio2].compactMap { $0 } }
}

public struct SetData: Codable, Hashable, Sendable {
    public var reps: Int
    public var weight: Double
    public var done: Bool
    public var isPR: Bool
    public init(reps: Int, weight: Double, done: Bool = false, isPR: Bool = false) {
        self.reps = reps; self.weight = weight; self.done = done; self.isPR = isPR
    }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        reps = try c.decode(Int.self, forKey: .reps)
        weight = try c.decode(Double.self, forKey: .weight)
        done = try c.decodeIfPresent(Bool.self, forKey: .done) ?? false
        isPR = try c.decodeIfPresent(Bool.self, forKey: .isPR) ?? false
    }
    enum CodingKeys: String, CodingKey { case reps, weight, done, isPR }
}

public struct CardioData: Codable, Hashable, Sendable {
    public var actual: Double
    public var done: Bool
    public init(actual: Double, done: Bool = false) { self.actual = actual; self.done = done }
}

public struct GymDay: Codable, Hashable, Sendable {
    public var sets: [String: SetData]       // key "<exerciseId>_<setIndex>"
    public var cardio: [String: CardioData]  // key: cardio id
    public var notes: [String: String]       // key: exercise id

    public init(sets: [String: SetData] = [:], cardio: [String: CardioData] = [:], notes: [String: String] = [:]) {
        self.sets = sets; self.cardio = cardio; self.notes = notes
    }

    public static func key(_ exerciseID: String, _ setIndex: Int) -> String { "\(exerciseID)_\(setIndex)" }

    enum CodingKeys: String, CodingKey { case sets, cardio, notes }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sets = try c.decodeIfPresent([String: SetData].self, forKey: .sets) ?? [:]
        cardio = try c.decodeIfPresent([String: CardioData].self, forKey: .cardio) ?? [:]
        notes = try c.decodeIfPresent([String: String].self, forKey: .notes) ?? [:]
    }
}

// MARK: - To-dos, weight, log

public struct Todo: Codable, Hashable, Identifiable, Sendable {
    public var id: Int
    public var title: String
    public var notes: String
    public var due: String?
    public var dueTime: String?   // optional, backend may add
    public var priority: String   // low | normal | high
    public var done: Bool
    public var source: String
    public var sectionId: Int?    // nil = not in a section
    public var steps: [TodoStep]

    public init(id: Int, title: String, notes: String = "", due: String? = nil, dueTime: String? = nil,
                priority: String = "normal", done: Bool = false, source: String = "app", sectionId: Int? = nil, steps: [TodoStep] = []) {
        self.id = id; self.title = title; self.notes = notes; self.due = due; self.dueTime = dueTime
        self.priority = priority; self.done = done; self.source = source; self.sectionId = sectionId; self.steps = steps
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        due = try c.decodeIfPresent(String.self, forKey: .due)
        dueTime = try c.decodeIfPresent(String.self, forKey: .dueTime)
        priority = try c.decodeIfPresent(String.self, forKey: .priority) ?? "normal"
        done = try c.decodeIfPresent(Bool.self, forKey: .done) ?? false
        source = try c.decodeIfPresent(String.self, forKey: .source) ?? "app"
        sectionId = try c.decodeIfPresent(Int.self, forKey: .sectionId)
        steps = try c.decodeIfPresent([TodoStep].self, forKey: .steps) ?? []
    }
    enum CodingKeys: String, CodingKey { case id, title, notes, due, dueTime, priority, done, source, sectionId, steps }

    /// `due` is YYYY-MM-DD, so string comparison orders dates.
    public func isOverdue(today: String) -> Bool { !done && (due.map { $0 < today } ?? false) }
}

public struct WeightPoint: Codable, Hashable, Sendable {
    public var date: String
    public var weight: Double
}

public struct LogEntry: Codable, Hashable, Identifiable, Sendable {
    public var id: Int
    public var date: String
    public var dow: Int
    public var label: String
    public var type: String
    public var timestamp: String
    public var isGym: Bool { type == "gym" || type == "pr" }
}
