import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest
@testable import TrackerCore

final class ReminderImportTests: XCTestCase {
    let t = MockTransport()
    var api: TrackerAPI { TrackerAPI(baseURL: "https://tracker.example.com", apiKey: "k", transport: t)! }

    func reminder(_ id: String, _ title: String = "Buy milk", due: DateComponents? = nil, priority: Int = 0) -> ImportableReminder {
        ImportableReminder(sharedID: id, localID: "local-\(id)", title: title, due: due, priority: priority, calendar: london)
    }

    /// Answers like the server: confirms the key it was sent.
    func confirm(_ r: URLRequest) -> (Int, String) { (201, #"{"id":1,"title":"x","importKey":"\#(t.bodyJSON(r)["importKey"] as? String ?? "")"}"#) }

    func testOnlyTheTrackerList() {
        for name in ["Tracker", "tracker", " Tracker "] { XCTAssertTrue(ReminderImport.isTrackerList(name), name) }
        for name in ["", "Reminders", "Tracker 2", "Fitness tracker"] { XCTAssertFalse(ReminderImport.isTrackerList(name), name) }
    }

    func testSendsEachReminderOnce() async {
        t.handler = confirm
        let list = [reminder("a"), reminder("b", "Call mum")]
        let first = await ReminderImport.run(list, sent: [], api: api)
        XCTAssertNil(first.error)
        XCTAssertEqual(t.requests.map { t.bodyJSON($0)["importKey"] as? String }, ["a", "b"])
        XCTAssertEqual(t.bodyJSON()["title"] as? String, "Call mum")
        XCTAssertEqual(t.bodyJSON()["source"] as? String, "reminders")

        let second = await ReminderImport.run(list, sent: first.sent, api: api)
        XCTAssertEqual(t.requests.count, 2, "nothing is sent again")
        XCTAssertEqual(second.sent, first.sent)
    }

    func testAReminderWhoseSharedIDChangesIsStillKnown() async {
        t.handler = confirm
        let before = ImportableReminder(sharedID: nil, localID: "local", title: "Buy milk", calendar: london)
        let after = ImportableReminder(sharedID: "shared", localID: "local", title: "Buy milk", calendar: london)
        XCTAssertEqual(before.key, "local")
        let first = await ReminderImport.run([before], sent: [], api: api)
        _ = await ReminderImport.run([after], sent: first.sent, api: api)
        XCTAssertEqual(t.requests.count, 1)
    }

    func testWithoutAServerNothingIsLost() async {
        t.handler = { _ in throw APIError.unreachable }
        let list = [reminder("a"), reminder("b")]
        let failed = await ReminderImport.run(list, sent: [], api: api)
        XCTAssertEqual(failed.error as? APIError, .unreachable)
        XCTAssertEqual(failed.sent, [])
        XCTAssertEqual(t.requests.count, 1, "stops at the first failure")

        t.handler = confirm
        let retried = await ReminderImport.run(list, sent: failed.sent, api: api)
        XCTAssertNil(retried.error)
        XCTAssertEqual(retried.sent, ["a", "local-a", "b", "local-b"])
    }

    func testAnAnswerThatDoesNotConfirmTheKeyIsAFailure() async {
        for body in ["<html>login</html>", #"{"id":1,"title":"x"}"#] {
            t.handler = { _ in (200, body) }
            let out = await ReminderImport.run([reminder("a")], sent: [], api: api)
            XCTAssertEqual(out.error as? APIError, .unexpectedResponse)
            XCTAssertEqual(out.sent, [])
        }
    }

    func testARefusedReminderDoesNotHoldUpTheRestButSigningOutDoes() async {
        t.handler = { [self] r in t.bodyJSON(r)["importKey"] as? String == "a" ? (400, #"{"error":"no"}"#) : confirm(r) }
        let refused = await ReminderImport.run([reminder("a"), reminder("b")], sent: [], api: api)
        XCTAssertEqual(refused.sent, ["b", "local-b"])
        XCTAssertEqual(refused.error as? APIError, .server("no", status: 400))

        t.requests = []
        t.handler = { _ in (401, #"{"error":"Unauthorized"}"#) }
        let signedOut = await ReminderImport.run([reminder("a"), reminder("b")], sent: [], api: api)
        XCTAssertEqual(t.requests.count, 1)
        XCTAssertEqual((signedOut.error as? APIError)?.isUnauthorized, true)
    }

    func testBlankRemindersAreSkippedAndFinishedOnesForgotten() async {
        t.handler = confirm
        let out = await ReminderImport.run([reminder("a", "  ")], sent: ["old", "local-old"], api: api)
        XCTAssertEqual(t.requests.count, 0)
        XCTAssertEqual(out.sent, [])
    }

    func testDueDateTimeAndPriority() {
        let allDay = reminder("a", due: DateComponents(year: 2026, month: 12, day: 25))
        XCTAssertEqual([allDay.due, allDay.dueTime], ["2026-12-25", nil])
        let timed = reminder("a", due: DateComponents(year: 2026, month: 12, day: 5, hour: 9, minute: 5))
        XCTAssertEqual([timed.due, timed.dueTime], ["2026-12-05", "09:05"])
        let none = reminder("a")
        XCTAssertEqual([none.due, none.dueTime], [nil, nil])

        let mumbai = TimeZone(identifier: "Asia/Kolkata")!
        let late = reminder("a", due: DateComponents(timeZone: mumbai, year: 2026, month: 12, day: 25, hour: 2, minute: 0))
        XCTAssertEqual([late.due, late.dueTime], ["2026-12-24", "20:30"], "a time set in another zone is shown in this one")
        let day = reminder("a", due: DateComponents(timeZone: mumbai, year: 2026, month: 12, day: 25))
        XCTAssertEqual([day.due, day.dueTime], ["2026-12-25", nil], "an all-day reminder keeps its day")

        XCTAssertEqual([0, 1, 4, 5, 6, 9].map { reminder("a", priority: $0).priority }, ["normal", "high", "high", "normal", "low", "low"])
    }
}
