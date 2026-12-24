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

    func testOnlyTheToDoAndGroceryLists() {
        for name in ["To Do", "To-Do", "Todo", "to do", " TO DO ", "To‑do", "To Do List"] { XCTAssertEqual(ImportList(title: name), .toDo, name) }
        for name in ["Grocery", "Groceries", "grocery list", "Groceries 🛒"] { XCTAssertEqual(ImportList(title: name), .groceries, name) }
        for name in ["", "Reminders", "Tracker", "To Do 2", "Work to do", "Shopping"] { XCTAssertNil(ImportList(title: name), name) }
    }

    func groceries(_ id: String) -> ImportableReminder { ImportableReminder(list: .groceries, sharedID: id, localID: "local-\(id)", title: "Milk") }

    func testGroceriesGoInTheirSectionWhichIsMadeOnce() async {
        t.handler = { [self] r in
            guard r.url?.path == "/api/todo-sections" else { return confirm(r) }
            return r.httpMethod == "GET" ? (200, #"[{"id":4,"name":"Home"}]"#) : (201, #"{"id":7,"name":"Groceries"}"#)
        }
        let out = await ReminderImport.run([reminder("a"), groceries("b"), groceries("c")], sent: [], api: api)
        XCTAssertNil(out.error)
        let todos = t.requests.filter { $0.url?.path == "/api/todos" }
        XCTAssertEqual(todos.map { t.bodyJSON($0)["sectionId"] as? Int }, [nil, 7, 7])
        XCTAssertEqual(t.requests.count, 5, "sections are read once and made once")

        t.requests = []
        _ = await ReminderImport.run([groceries("b")], sent: out.sent, api: api)
        XCTAssertEqual(t.requests.count, 0, "a deleted section only comes back with a new grocery")
    }

    func testAnExistingGrocerySectionIsUsed() async {
        t.handler = { [self] r in r.url?.path == "/api/todo-sections" ? (200, #"[{"id":4,"name":"grocery"}]"#) : confirm(r) }
        _ = await ReminderImport.run([groceries("b")], sent: [], api: api)
        XCTAssertEqual(t.requests.map(\.httpMethod), ["GET", "POST"])
        XCTAssertEqual(t.bodyJSON()["sectionId"] as? Int, 4)
    }

    func testGroceriesWaitWhenTheirSectionCannotBeMadeButToDosDoNot() async {
        t.handler = { [self] r in r.url?.path == "/api/todo-sections" ? (409, #"{"error":"no"}"#) : confirm(r) }
        let out = await ReminderImport.run([groceries("b"), reminder("a")], sent: [], api: api)
        XCTAssertNotNil(out.error)
        XCTAssertEqual(out.sent, ["a", "local-a"])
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

    // MARK: removing

    func dated(_ due: DateComponents? = nil, alarms: [Date] = [], keep: Bool = false) -> ImportableReminder {
        ImportableReminder(sharedID: "a", localID: "local-a", title: "Call mum", due: due, alarms: alarms, keep: keep, calendar: london)
    }

    func testAReminderIsKeptUntilItsAlertHasPassed() {
        XCTAssertEqual(dated().removableFrom, .distantPast)
        let day = DateComponents(year: 2026, month: 12, day: 25)
        XCTAssertEqual(dated(day).removableFrom, at("2026-12-26", "00:00"), "all day: until the day is over")
        var timed = day; timed.hour = 17; timed.minute = 30
        XCTAssertEqual(dated(timed).removableFrom, at("2026-12-25", "17:30"))
        XCTAssertEqual(dated(timed, alarms: [at("2026-12-25", "09:00"), at("2026-12-25", "18:00")]).removableFrom, at("2026-12-25", "18:00"))
        XCTAssertEqual(dated(alarms: [at("2026-12-25", "09:00")]).removableFrom, at("2026-12-25", "09:00"))
        XCTAssertEqual(dated(keep: true).removableFrom, .distantFuture)
        XCTAssertEqual(dated(timed, keep: true).removableFrom, .distantFuture)
        XCTAssertEqual(dated(DateComponents(hour: 9)).removableFrom, .distantFuture, "a date that can't be read")
    }

    func testOnlyConfirmedRemindersAreRemoved() async {
        t.handler = confirm
        let now = at("2026-12-25", "12:00")
        let later = reminder("later", due: DateComponents(year: 2026, month: 12, day: 25, hour: 17, minute: 0))
        let list = [reminder("a"), later, reminder("blank", " ")]
        let ok = await ReminderImport.run(list, sent: [], api: api)
        XCTAssertEqual(ReminderImport.removable(list, after: ok, now: now).map(\.key), ["a"])
        XCTAssertEqual(ReminderImport.removable(list, after: ok, now: at("2026-12-25", "17:00")).map(\.key), ["a", "later"])

        // Imported by an earlier version, which left it in Reminders.
        let old = await ReminderImport.run([reminder("a")], sent: ["a"], api: api)
        XCTAssertEqual(ReminderImport.removable([reminder("a")], after: old, now: now).map(\.key), ["a"])
    }

    func testNothingIsRemovedWhileSomethingIsStillWaiting() async {
        t.handler = { [self] r in t.bodyJSON(r)["importKey"] as? String == "b" ? (400, #"{"error":"no"}"#) : confirm(r) }
        let list = [reminder("a"), reminder("b")]
        let partly = await ReminderImport.run(list, sent: [], api: api)
        XCTAssertEqual(partly.sent, ["a", "local-a"])
        XCTAssertEqual(ReminderImport.removable(list, after: partly, now: at("2026-12-25", "12:00")), [])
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
