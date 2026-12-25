import XCTest
@testable import TrackerCore

final class PlanChatHistoryTests: XCTestCase {
    let day = "2026-12-25"
    let noon = at("2026-12-25", "12:00")
    let proposal = PlanChatResponse(reply: "Moved it.", ops: [PlanOp(.addTodo, title: "x")], proposalId: "p_1")

    /// Saves and loads, like closing and opening the app.
    private func reopened(_ h: PlanChatHistory) throws -> PlanChatHistory {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("sub/chat.json")
        try h.save(to: file)
        return PlanChatHistory.load(from: file)
    }

    func testTheChatIsStillThereAfterReopening() throws {
        var h = PlanChatHistory()
        let m = h.send("Move the gym", date: day, hasPhoto: true, now: noon)
        h.answer(m.id, with: proposal, now: noon)
        let results = [OpResult(index: 0, ok: true)]
        XCTAssertNotNil(h.beginApplying(h.messages[1].id))
        h.finishApplying(h.messages[1].id, results)

        let again = try reopened(h)
        XCTAssertEqual(again.messages.map(\.text), ["Move the gym", "Moved it."])
        XCTAssertEqual(again.messages.map(\.id), h.messages.map(\.id))
        XCTAssertTrue(again.messages[0].hadPhoto)
        XCTAssertEqual(again.messages[1].ops.first?.title, "x")
        XCTAssertEqual(again.messages[1].outcome, .applied(results))
        XCTAssertEqual(again.messages[1].rows, h.messages[1].rows)
        XCTAssertEqual(again.messages[1].rows.count, 1)
    }

    func testAMissingOrBrokenFileIsAnEmptyChat() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        XCTAssertTrue(PlanChatHistory.load(from: file).messages.isEmpty)
        try Data("nope".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        XCTAssertTrue(PlanChatHistory.load(from: file).messages.isEmpty)
    }

    func testAProposalIsAppliedOnlyOnce() {
        var h = PlanChatHistory()
        h.answer(h.send("a", date: day).id, with: proposal)
        let id = h.messages[1].id
        XCTAssertEqual(h.beginApplying(id)?.proposalId, "p_1")
        XCTAssertNil(h.beginApplying(id), "a second tap while applying")
        h.dismiss(id)
        XCTAssertEqual(h.messages[1].outcome, .applying)
        h.finishApplying(id, [])
        XCTAssertNil(h.beginApplying(id))
    }

    func testProposalsCannotBeAppliedAfterReopening() throws {
        var h = PlanChatHistory()
        h.answer(h.send("a", date: day).id, with: proposal)
        h.answer(h.send("b", date: day).id, with: proposal)
        _ = h.beginApplying(h.messages[3].id)
        var again = try reopened(h)
        XCTAssertEqual(again.messages[1].outcome, .expired)
        XCTAssertEqual(again.messages[3].outcome, .unknown)
        XCTAssertNil(again.beginApplying(again.messages[1].id))
        XCTAssertNil(again.beginApplying(again.messages[3].id))
    }

    func testAFailedMessageIsRetriedUnderTheSameIdAtTheEnd() {
        var h = PlanChatHistory()
        let first = h.send("a", date: "2026-12-24", now: noon)
        XCTAssertNil(h.retry(first.id, today: day), "still waiting")
        h.fail(first.id, "Cannot reach the server")
        XCTAssertEqual(h.messages[0].failure, "Cannot reach the server")
        h.answer(h.send("b", date: day, now: noon).id, with: proposal, now: noon)

        let again = h.retry(first.id, today: day, now: noon)
        XCTAssertEqual(again?.id, first.id)
        XCTAssertEqual(again?.date, day, "a day that has passed is not planned any more")
        XCTAssertEqual(h.messages.map(\.text), ["b", "Moved it.", "a"])
        XCTAssertTrue(h.messages[2].waiting)
        XCTAssertNil(h.messages[2].failure)
    }

    func testAMessageLeftWaitingCanStillGetItsAnswerAfterReopening() throws {
        var h = PlanChatHistory()
        let m = h.send("a", date: day)
        var again = try reopened(h)
        XCTAssertEqual(again.waiting?.id, m.id)
        again.answer(m.id, with: proposal)
        XCTAssertNil(again.waiting)
        XCTAssertEqual(again.messages[1].outcome, .pending)
    }

    func testClaudeGetsTheRecentConversationOnly() {
        var h = PlanChatHistory()
        h.answer(h.send("yesterday", date: day, now: noon.addingTimeInterval(-86_400)).id, with: proposal, now: noon.addingTimeInterval(-86_400))
        h.fail(h.send("lost", date: day, now: noon).id, "x")
        h.note("Couldn't open that photo.", now: noon)
        h.answer(h.send("hi", date: day, now: noon).id, with: proposal, now: noon)
        let m = h.send("new", date: day, now: noon)
        XCTAssertEqual(h.context(for: m.id, now: noon), [PlanChatTurn(role: "user", text: "hi"), PlanChatTurn(role: "assistant", text: "Moved it.")])
        for _ in 0..<10 { h.answer(h.send("more", date: day, now: noon).id, with: proposal, now: noon) }
        XCTAssertEqual(h.context(for: h.send("last", date: day, now: noon).id, now: noon).count, 8)
    }

    func testAppliedChangesFoldToOneLine() {
        let row = PlanOpRow(emoji: "", title: "Gym")
        XCTAssertEqual(PlanChatHistory.shortList([row]), "Gym")
        XCTAssertEqual(PlanChatHistory.shortList([row, row, row]), "Gym and 2 more")
    }

    func testAnAnswerToAClearedChatIsDropped() {
        var h = PlanChatHistory()
        let m = h.send("a", date: day)
        h = PlanChatHistory()
        h.answer(m.id, with: proposal)
        h.fail(m.id, "x")
        XCTAssertTrue(h.messages.isEmpty)
    }

    func testOnlyTheNewestMessagesAreKept() {
        var h = PlanChatHistory()
        for i in 0..<205 { h.note("\(i)") }
        XCTAssertEqual(h.messages.count, 200)
        XCTAssertEqual(h.messages.first?.text, "5")
    }

    func testDaysAreMarkedWhereTheyStart() {
        var h = PlanChatHistory()
        h.note("a", now: at("2026-12-24", "23:50"))
        h.note("b", now: at("2026-12-25", "00:10"))
        h.note("c", now: noon)
        XCTAssertEqual((0..<3).map { h.startsDay(at: $0, calendar: london) }, [true, true, false])
        XCTAssertFalse(h.startsDay(at: 3))
    }
}
