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
