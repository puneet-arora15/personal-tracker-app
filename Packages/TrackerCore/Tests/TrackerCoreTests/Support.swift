import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest
@testable import TrackerCore

let london: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "Europe/London")!
    c.firstWeekday = 2
    return c
}()

func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    try JSONDecoder().decode(T.self, from: Data(json.utf8))
}

/// "2026-12-22" + "07:05" in London time.
func at(_ day: String, _ hhmm: String) -> Date {
    DateKey.instant(day, minutes: TimeOfDay(hhmm)!.minutes, calendar: london)
}

/// The real schedule day captured from the backend.
func fixtureBlocks() throws -> [Block] { try decode([Block].self, Fixtures.scheduleDay) }
func fixturePlan() throws -> DayPlan { DayPlan(date: Fixtures.scheduleDate, blocks: try fixtureBlocks(), calendar: london) }
func block(_ id: Int, _ time: String, _ title: String, items: [Item] = [], end: String? = nil, gym: Bool = false, bookend: Bool = false) -> Block {
    Block(serverID: id, time: time, endTime: end, label: "", title: title, emoji: "", isGym: gym, gymKey: gym ? "Upper Push" : "", isBookend: bookend, items: items)
}

// MARK: - Transports

final class MockTransport: Transport, @unchecked Sendable {
    var requests: [URLRequest] = []
    var handler: (URLRequest) throws -> (Int, String) = { _ in (200, "{}") }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        requests.append(request)
        let (status, body) = try handler(request)
        let resp = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        return (Data(body.utf8), resp)
    }

    var last: URLRequest { requests.last! }
    func bodyJSON(_ r: URLRequest? = nil) -> [String: Any] {
        guard let d = (r ?? last).httpBody, let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return [:] }
        return o
    }
}

/// A tiny in-memory copy of the tracker server's schedule + to-do endpoints, mirroring how the real
/// server behaves (ordering by `position`, new blocks appended with position 999, PUT updating columns).
final class FakeServer: Transport, @unchecked Sendable {
    struct Row { var id: Int; var position: Double; var date: String; var block: Block }
    var rows: [Row] = []
    var todos: [Todo] = []
    var nextID = 1000
    var requests: [String] = []

    init(date: String, blocks: [Block]) {
        for (i, b) in blocks.enumerated() { rows.append(Row(id: b.serverID ?? i, position: Double((i + 1) * 10), date: date, block: b)) }
    }

    func blocks(_ date: String) -> [Block] {
        rows.filter { $0.date == date }.sorted { $0.position < $1.position }.map { r in
            var b = r.block; b.serverID = r.id; return b
        }
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let url = request.url!, method = request.httpMethod ?? "GET"
        let path = url.path.replacingOccurrences(of: "/api", with: "")
        requests.append("\(method) \(path)")
        let q = Dictionary(uniqueKeysWithValues: (URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        let body = (request.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]) ?? [:]
        func ok(_ any: Any, _ status: Int = 200) -> (Data, HTTPURLResponse) {
            (try! JSONSerialization.data(withJSONObject: any), HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
        func encodeBlock(_ b: Block) -> Any { try! JSONSerialization.jsonObject(with: JSONEncoder().encode(b)) }

        switch (method, path) {
        case ("GET", "/schedule"):
            return ok(blocks(q["date"] ?? "").map(encodeBlock))
        case ("POST", "/schedule"):
            var b = Block(time: body["startTime"] as! String, title: body["title"] as! String)
            apply(body, to: &b)
            let row = Row(id: nextID, position: (body["position"] as? Double) ?? 999, date: body["date"] as! String, block: b)
            nextID += 1; rows.append(row)
            var out = b; out.serverID = row.id
            return ok(encodeBlock(out))
        case ("PATCH", "/schedule/reorder"):
            for o in body["order"] as! [[String: Any]] {
                if let i = rows.firstIndex(where: { $0.id == o["id"] as! Int }) { rows[i].position = Double(o["position"] as! Int) }
            }
            return ok(["ok": true])
        case ("GET", "/todos"):
            return ok(try! JSONSerialization.jsonObject(with: JSONEncoder().encode(todos)))
        case ("POST", "/todos"):
            let t = Todo(id: nextID, title: body["title"] as! String, due: body["due"] as? String, priority: (body["priority"] as? String) ?? "normal", sectionId: body["sectionId"] as? Int)
            nextID += 1; todos.append(t)
            return ok(try! JSONSerialization.jsonObject(with: JSONEncoder().encode(t)), 201)
        default: break
        }
        if path.hasPrefix("/schedule/"), let id = Int(path.dropFirst("/schedule/".count)), let i = rows.firstIndex(where: { $0.id == id }) {
            if method == "PUT" { apply(body, to: &rows[i].block); var b = rows[i].block; b.serverID = id; return ok(encodeBlock(b)) }
            if method == "DELETE" { rows.remove(at: i); return ok(["ok": true]) }
        }
        if path.hasPrefix("/todos/"), let id = Int(path.dropFirst("/todos/".count)), let i = todos.firstIndex(where: { $0.id == id }) {
            if method == "PATCH" {
                if let d = body["done"] as? Bool { todos[i].done = d }
                if let t = body["title"] as? String { todos[i].title = t }
                if let d = body["due"] as? String { todos[i].due = d.isEmpty ? nil : d }
                if let s = body["sectionId"] as? Int { todos[i].sectionId = s == TodoSection.none ? nil : s }
                return ok(["id": id])
            }
            if method == "DELETE" { todos.remove(at: i); return ok(["ok": true]) }
        }
        return ok(["error": "no route \(method) \(path)"], 404)
    }

    private func apply(_ body: [String: Any], to b: inout Block) {
        if let v = body["startTime"] as? String { b.time = v }
        if let v = body["endTime"] as? String { b.endTime = v.isEmpty ? nil : v }
        if let v = body["label"] as? String { b.label = v }
        if let v = body["title"] as? String { b.title = v }
        if let v = body["emoji"] as? String { b.emoji = v }
        if let v = body["note"] as? String { b.note = v }
        if let v = body["items"], let d = try? JSONSerialization.data(withJSONObject: v), let items = try? JSONDecoder().decode([Item].self, from: d) { b.items = items }
    }
}
