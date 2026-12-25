import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum APIError: Error, LocalizedError, Equatable {
    case server(String, status: Int)
    case unreachable
    case timeout
    /// The connection dropped while waiting, typically because iOS suspended the app.
    case connectionLost
    case unexpectedResponse

    /// The server no longer accepts the key.
    public var isUnauthorized: Bool {
        if case .server(_, status: 401) = self { return true }
        return false
    }

    public var errorDescription: String? {
        switch self {
        case .server(let m, _): return m
        case .unreachable: return "Cannot reach the server"
        case .timeout: return "The server did not respond"
        case .connectionLost: return "The connection was lost before the server answered"
        case .unexpectedResponse: return "Unexpected response from the server"
        }
    }
}

public protocol Transport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

public struct URLSessionTransport: Transport {
    public init() {}
    public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        var req = request
        req.timeoutInterval = request.url?.path.contains("/plan/chat") == true ? 95 : 30   // Claude can take a while to answer
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else { throw APIError.unexpectedResponse }
            return (data, http)
        } catch let e as APIError {
            throw e
        } catch let e as URLError where e.code == .timedOut {
            throw APIError.timeout
        } catch let e as URLError where e.code == .networkConnectionLost {
            throw APIError.connectionLost
        } catch {
            throw APIError.unreachable
        }
    }
}

/// Client for the tracker server's /api, authenticated with a bearer key.
public struct TrackerAPI: Sendable {
    public let baseURL: URL
    public let apiKey: String
    let transport: Transport

    public init?(baseURL: String, apiKey: String, transport: Transport = URLSessionTransport()) {
        var s = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix("/") { s.removeLast() }
        guard let url = URL(string: s), url.scheme?.hasPrefix("http") == true, url.host != nil, !apiKey.isEmpty else { return nil }
        self.baseURL = url
        self.apiKey = apiKey
        self.transport = transport
    }

    /// For the sign-in calls, which come before there is a key.
    init(signedOut url: URL, transport: Transport) {
        baseURL = url
        apiKey = ""
        self.transport = transport
    }

    // MARK: Plumbing

    func raw(_ method: String, _ path: String, query: [String: String] = [:], body: Any? = nil) async throws -> Data {
        var comps = URLComponents(url: baseURL.appendingPathComponent("api" + path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { comps.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) } }
        var req = URLRequest(url: comps.url!)
        req.httpMethod = method
        if !apiKey.isEmpty { req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization") }
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
        }
        let (data, http) = try await transport.send(req)
        if http.statusCode >= 400 {
            let message = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            throw APIError.server(message ?? "Server error (HTTP \(http.statusCode))", status: http.statusCode)
        }
        return data
    }

    func call<T: Decodable>(_ type: T.Type, _ method: String, _ path: String, query: [String: String] = [:], body: Any? = nil) async throws -> T {
        let data = try await raw(method, path, query: query, body: body)
        do { return try JSONDecoder().decode(T.self, from: data) } catch { throw APIError.unexpectedResponse }
    }

    func send(_ method: String, _ path: String, query: [String: String] = [:], body: Any? = nil) async throws {
        _ = try await raw(method, path, query: query, body: body)
    }

    /// Encodable → JSON object (so bodies can mix typed values and plain fields).
    static func object<T: Encodable>(_ v: T) -> Any {
        guard let data = try? JSONEncoder().encode(v), let o = try? JSONSerialization.jsonObject(with: data) else { return [:] }
        return o
    }

    // MARK: Schedule, ticks

    public func schedule(date: String) async throws -> [Block] { try await call([Block].self, "GET", "/schedule", query: ["date": date]) }

    public func checks(date: String) async throws -> [String: CheckState] {
        try await call([String: CheckState].self, "GET", "/checks", query: ["date": date])
    }

    /// Toggles a tick. Returns the new state.
    public func toggleCheck(date: String, dow: Int, item: Item) async throws -> CheckState {
        struct R: Decodable { var done: Bool; var timestamp: String? }
        let r = try await call(R.self, "POST", "/checks", body: ["date": date, "dow": dow, "key": item.id, "label": item.label, "type": item.type])
        return CheckState(done: r.done, timestamp: r.timestamp ?? "")
    }

    // MARK: Gym

    public func gymPlans() async throws -> [String: GymPlan] { try await call([String: GymPlan].self, "GET", "/gym/plans") }
    public func gym(date: String) async throws -> GymDay { try await call(GymDay.self, "GET", "/gym", query: ["date": date]) }

    func setBody(date: String, dow: Int, ex: Exercise, setIndex: Int, reps: Int, weight: Double) -> [String: Any] {
        ["date": date, "dow": dow, "exercise": ex.id, "setIndex": setIndex, "reps": reps, "weight": weight,
         "unit": ex.unit, "planReps": ex.reps, "planWeight": ex.weight]
    }

    public func saveSet(date: String, dow: Int, ex: Exercise, setIndex: Int, reps: Int, weight: Double) async throws -> Bool {
        struct R: Decodable { var isPR: Bool }
        return try await call(R.self, "POST", "/gym/set", body: setBody(date: date, dow: dow, ex: ex, setIndex: setIndex, reps: reps, weight: weight)).isPR
    }

    public func toggleSetDone(date: String, dow: Int, ex: Exercise, setIndex: Int, reps: Int, weight: Double) async throws -> (done: Bool, isPR: Bool) {
        struct R: Decodable { var done: Bool; var isPR: Bool }
        var body = setBody(date: date, dow: dow, ex: ex, setIndex: setIndex, reps: reps, weight: weight)
        body["exName"] = ex.name
        let r = try await call(R.self, "POST", "/gym/set-done", body: body)
        return (r.done, r.isPR)
    }

    func cardioBody(date: String, dow: Int, c: Cardio, actual: Double) -> [String: Any] {
        ["date": date, "dow": dow, "cardioId": c.id, "name": c.name, "actual": actual, "planVal": c.defaultVal, "unit": c.unit]
    }

    public func saveCardio(date: String, dow: Int, cardio: Cardio, actual: Double) async throws {
        try await send("POST", "/gym/cardio", body: cardioBody(date: date, dow: dow, c: cardio, actual: actual))
    }

    public func toggleCardioDone(date: String, dow: Int, cardio: Cardio, actual: Double) async throws -> Bool {
        struct R: Decodable { var done: Bool }
        return try await call(R.self, "POST", "/gym/cardio-done", body: cardioBody(date: date, dow: dow, c: cardio, actual: actual)).done
    }

    public func saveNote(date: String, exercise: String, note: String) async throws {
        try await send("POST", "/gym/note", body: ["date": date, "exercise": exercise, "note": note])
    }

    // MARK: Weight

    public func weight(date: String) async throws -> Double? {
        struct R: Decodable { var weight: Double? }
        return try await call(R.self, "GET", "/weight", query: ["date": date]).weight
    }

    public func weightHistory(from: String, days: Int = 30) async throws -> [WeightPoint] {
        try await call([WeightPoint].self, "GET", "/weight", query: ["from": from, "days": String(days)])
    }

    /// `nil` clears the day's weigh-in.
    public func saveWeight(date: String, kg: Double?) async throws {
        try await send("POST", "/weight", body: ["date": date, "weight": kg as Any? ?? NSNull()])
    }

    // MARK: Week, log, stats

    /// Days (Mon = 0) with badminton booked in the week starting [weekStart].
    public func badmintonDays(weekStart: String) async throws -> Set<Int> {
        let data = try await raw("GET", "/week-config", query: ["weekStart": weekStart])
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let arr = obj["badmintonDays"] as? [Any] else { return [] }
        return Set(arr.compactMap { ($0 as? Int) ?? (($0 as? [String: Any])?["dow"] as? Int) })
    }

    public func log(weekStart: String) async throws -> [LogEntry] { try await call([LogEntry].self, "GET", "/log", query: ["weekStart": weekStart]) }
    public func stats(days: Int) async throws -> Stats { try await call(Stats.self, "GET", "/stats", query: ["days": String(days)]) }

    // MARK: Apple Health (servers with the `health-data` capability)

    /// Replaces what the server has for these days, so repeating it is safe.
    func syncHealth(days: [HealthDay], workouts: [HealthWorkout]) async throws {
        struct Body: Encodable { var days: [HealthDay]; var workouts: [HealthWorkout] }
        try await send("POST", "/health-data/sync", body: TrackerAPI.object(Body(days: days, workouts: workouts)))
    }

    public func health(days: Int) async throws -> HealthStats { try await call(HealthStats.self, "GET", "/health-data", query: ["days": String(days)]) }

    public func deleteHealth() async throws { try await send("DELETE", "/health-data") }

    // MARK: To-dos

    public func todos(status: String = "all") async throws -> [Todo] { try await call([Todo].self, "GET", "/todos", query: ["status": status]) }

    @discardableResult
    public func addTodo(title: String, due: String? = nil, dueTime: String? = nil, priority: String = "normal", sectionId: Int? = nil, steps: [TodoStep]? = nil, source: String = "app") async throws -> Todo {
        var body: [String: Any] = ["title": title, "priority": priority, "source": source]
        if let due { body["due"] = due }
        if let dueTime { body["dueTime"] = dueTime }
        if let sectionId { body["sectionId"] = sectionId }
        if let steps { body["steps"] = Self.json(steps) }
        return try await call(Todo.self, "POST", "/todos", body: body)
    }

    /// Safe to repeat: the server adds one to-do per key and confirms the key either way.
    func importTodo(_ r: ImportableReminder, sectionId: Int? = nil) async throws {
        struct R: Decodable { var importKey: String }
        var body: [String: Any] = ["title": r.title, "notes": r.notes, "priority": r.priority, "source": "reminders", "importKey": r.key]
        if let due = r.due { body["due"] = due }
        if let dueTime = r.dueTime { body["dueTime"] = dueTime }
        if let sectionId { body["sectionId"] = sectionId }
        guard try await call(R.self, "POST", "/todos", body: body).importKey == r.key else { throw APIError.unexpectedResponse }
    }

    /// Any field left nil is unchanged; pass `due: ""` to clear the date and `sectionId: TodoSection.none` to take it out of its section.
    public func updateTodo(id: Int, title: String? = nil, due: String? = nil, dueTime: String? = nil, priority: String? = nil, done: Bool? = nil, sectionId: Int? = nil, steps: [TodoStep]? = nil) async throws {
        var body: [String: Any] = [:]
        if let title { body["title"] = title }
        if let due { body["due"] = due }
        if let dueTime { body["dueTime"] = dueTime }
        if let priority { body["priority"] = priority }
        if let done { body["done"] = done }
        if let sectionId { body["sectionId"] = sectionId }
        if let steps { body["steps"] = Self.json(steps) }
        try await send("PATCH", "/todos/\(id)", body: body)
    }

    private static func json(_ steps: [TodoStep]) -> [[String: Any]] {
        steps.map { ["title": $0.title, "minutes": $0.minutes as Any? ?? NSNull(), "done": $0.done] }
    }

    /// Claude's idea of how to split a task. Nothing is saved.
    public func suggestSteps(title: String, notes: String) async throws -> [TodoStep] {
        struct R: Decodable { var steps: [TodoStep] }
        return try await call(R.self, "POST", "/plan/steps", body: ["title": title, "notes": notes]).steps
    }

    public func deleteTodo(id: Int) async throws { try await send("DELETE", "/todos/\(id)") }

    // MARK: To-do sections (servers with the `todo-sections` capability)

    public func todoSections() async throws -> [TodoSection] { try await call([TodoSection].self, "GET", "/todo-sections") }

    @discardableResult
    public func addTodoSection(name: String) async throws -> TodoSection { try await call(TodoSection.self, "POST", "/todo-sections", body: ["name": name]) }

    public func renameTodoSection(id: Int, name: String) async throws { try await send("PATCH", "/todo-sections/\(id)", body: ["name": name]) }

    /// `ids` must be every section, in the new order.
    public func orderTodoSections(ids: [Int]) async throws { try await send("PUT", "/todo-sections/order", body: ["ids": ids]) }

    /// The section's to-dos stay, without a section.
    public func deleteTodoSection(id: Int) async throws { try await send("DELETE", "/todo-sections/\(id)") }

    // MARK: Planning rules (servers with the `plan-rules` capability)

    public func planRules() async throws -> [PlanRule] { try await call([PlanRule].self, "GET", "/plan-rules") }

    @discardableResult
    public func addPlanRule(_ text: String) async throws -> PlanRule { try await call(PlanRule.self, "POST", "/plan-rules", body: ["text": text]) }

    public func updatePlanRule(id: Int, text: String) async throws { try await send("PATCH", "/plan-rules/\(id)", body: ["text": text]) }

    public func deletePlanRule(id: Int) async throws { try await send("DELETE", "/plan-rules/\(id)") }

    // MARK: Planning and schedule changes

    public struct Capabilities: Decodable, Sendable {
        public var features: [String]
        public func has(_ f: String) -> Bool { features.contains(f) }
    }

    public func capabilities() async throws -> Capabilities { try await call(Capabilities.self, "GET", "/capabilities") }

    /// Asks Claude. The server finishes the answer even if the phone goes away, and gives the same answer to the same
    /// `requestId`, so an answer lost while the app was in the background is asked for again.
    /// `returned` waits until the app is in front, and says whether it had left the screen since the last try.
    public func planChat(_ request: PlanChatRequest, returned: () async -> Bool = { false }) async throws -> PlanChatResponse {
        let body = TrackerAPI.object(request)
        return try await untilAnswered(returned) { try await call(PlanChatResponse.self, "POST", "/plan/chat", body: body) }
    }

    /// The answer to a message sent before the app was closed. Never starts a new one: 404 if the server has none.
    public func planChatAnswer(_ requestId: UUID, returned: () async -> Bool = { false }) async throws -> PlanChatResponse {
        try await untilAnswered(returned) { try await call(PlanChatResponse.self, "GET", "/plan/chat/\(requestId.uuidString)") }
    }

    private func untilAnswered(_ returned: () async -> Bool, _ ask: () async throws -> PlanChatResponse) async throws -> PlanChatResponse {
        var reconnected = false
        while true {
            do { return try await ask() } catch let e as APIError where [.timeout, .connectionLost, .unreachable].contains(e) {
                if await returned() { continue }
                guard e == .connectionLost, !reconnected else { throw e }
                reconnected = true
            }
        }
    }

    public func planApply(_ request: PlanApplyRequest) async throws -> PlanApplyResponse {
        try await call(PlanApplyResponse.self, "POST", "/plan/apply", body: TrackerAPI.object(request))
    }
}
