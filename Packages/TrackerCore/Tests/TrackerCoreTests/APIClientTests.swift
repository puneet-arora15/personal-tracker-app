import XCTest
@testable import TrackerCore

final class APIClientTests: XCTestCase {
    let t = MockTransport()
    var api: TrackerAPI { TrackerAPI(baseURL: "https://tracker.example.com/", apiKey: "k", transport: t)! }

    func respond(_ body: String, status: Int = 200) { t.handler = { _ in (status, body) } }

    func testRejectsBadConfiguration() {
        XCTAssertNil(TrackerAPI(baseURL: "not a url", apiKey: "k"))
        XCTAssertNil(TrackerAPI(baseURL: "ftp://x.com", apiKey: "k"))
        XCTAssertNil(TrackerAPI(baseURL: "https://x.com", apiKey: ""))
        XCTAssertEqual(TrackerAPI(baseURL: "https://x.com///", apiKey: "k")?.baseURL.absoluteString, "https://x.com")
    }

    func testSendsBearerKeyAndQuery() async throws {
        respond("[]")
        _ = try await api.schedule(date: "2026-12-22")
        XCTAssertEqual(t.last.url?.absoluteString, "https://tracker.example.com/api/schedule?date=2026-12-22")
        XCTAssertEqual(t.last.value(forHTTPHeaderField: "Authorization"), "Bearer k")
        XCTAssertEqual(t.last.httpMethod, "GET")
    }

    // MARK: errors

    func testServerErrorMessageIsPassedThrough() async {
        respond(#"{"error":"reps must be a whole number 0–99"}"#, status: 400)
        do { _ = try await api.saveSet(date: "d", dow: 0, ex: Exercise(id: "cp", name: "C", sets: 1, reps: 10, weight: 32, unit: "kg"), setIndex: 0, reps: 1234, weight: 30); XCTFail() }
        catch { XCTAssertEqual(error as? APIError, .server("reps must be a whole number 0–99", status: 400)) }
    }

    func testHTMLErrorPageFromATunnelBecomesAReadableMessage() async {
        respond("<html>Bad gateway</html>", status: 502)
        do { _ = try await api.todos(); XCTFail() }
        catch { XCTAssertEqual(error.localizedDescription, "Server error (HTTP 502)") }
    }

    func testHTMLOnA200IsReportedNotCrashedOn() async {
        respond("<html>login</html>", status: 200)
        do { _ = try await api.todos(); XCTFail() }
        catch { XCTAssertEqual(error as? APIError, .unexpectedResponse) }
    }

    func testServerErrorsKeepTheirMessage() async {
        respond(#"{"error":"not found"}"#, status: 404)
        do { try await api.deleteTodo(id: 9); XCTFail() }
        catch { XCTAssertEqual(error as? APIError, .server("not found", status: 404)) }
    }

    func testCapabilities() async throws {
        respond(#"{"version":1,"features":["plan-chat"]}"#)
        let c = try await api.capabilities()
        XCTAssertTrue(c.has("plan-chat"))
        XCTAssertFalse(c.has("todo-sections"))
    }

    func testTransportFailuresPropagate() async {
        t.handler = { _ in throw APIError.unreachable }
        do { _ = try await api.todos(); XCTFail() } catch { XCTAssertEqual(error as? APIError, .unreachable) }
    }

    func testChatIsAskedAgainOnceWhenTheConnectionDrops() async throws {
        let id = UUID()
        var request = PlanChatRequest(message: "x", date: "d", today: "d", timezone: "UTC")
        request.requestId = id
        var sent: [String?] = []
        t.handler = { _ in
            sent.append(self.t.bodyJSON()["requestId"] as? String)
            if sent.count == 1 { throw APIError.connectionLost }
            return (200, #"{"reply":"ok","ops":[]}"#)
        }
        let r = try await api.planChat(request)
        XCTAssertEqual(r.reply, "ok")
        XCTAssertEqual(sent, [id.uuidString, id.uuidString])

        t.handler = { _ in sent.append(nil); throw APIError.connectionLost }
        do { _ = try await api.planChat(request); XCTFail() } catch { XCTAssertEqual(error as? APIError, .connectionLost) }
        XCTAssertEqual(sent.count, 4)
    }

    func testAnAnswerLostWhileTheAppWasAwayIsFetchedOnReturn() async throws {
        var sent = 0
        t.handler = { _ in
            sent += 1
            if sent < 3 { throw sent == 1 ? APIError.timeout : .unreachable }
            return (200, #"{"reply":"ok"}"#)
        }
        let request = PlanChatRequest(message: "x", date: "d", today: "d", timezone: "UTC")
        let r = try await api.planChat(request) { true }
        XCTAssertEqual(r.reply, "ok")
        XCTAssertEqual(sent, 3)

        sent = 0
        do { _ = try await api.planChat(request); XCTFail() } catch { XCTAssertEqual(error as? APIError, .timeout) }
        XCTAssertEqual(sent, 1, "a real timeout with the app open is shown, not repeated")
    }

    func testAnswerFromBeforeTheAppClosedIsOnlyFetched() async throws {
        let id = UUID()
        respond(#"{"reply":"ok"}"#)
        _ = try await api.planChatAnswer(id)
        XCTAssertEqual(t.last.httpMethod, "GET")
        XCTAssertEqual(t.last.url?.path, "/api/plan/chat/\(id.uuidString)")
    }

    func testApplyIsNeverSentTwice() async {
        var sent = 0
        t.handler = { _ in sent += 1; throw APIError.connectionLost }
        do { _ = try await api.planApply(PlanApplyRequest(ops: [PlanOp(.addTodo, title: "x")])); XCTFail() } catch {
            XCTAssertTrue(OpResult.allFailed([PlanOp(.addTodo, title: "x")], error)[0].error!.contains("Check whether this was saved"))
        }
        XCTAssertEqual(sent, 1)
    }

    // MARK: request bodies

    func testToggleCheckBody() async throws {
        respond(#"{"done":true,"timestamp":"07:05"}"#)
        let s = try await api.toggleCheck(date: "2026-12-22", dow: 1, item: Item(id: "b1", label: "Banana", type: "meal"))
        XCTAssertEqual(s, CheckState(done: true, timestamp: "07:05"))
        XCTAssertEqual(t.bodyJSON()["key"] as? String, "b1")
        XCTAssertEqual(t.bodyJSON()["dow"] as? Int, 1)
        XCTAssertEqual(t.bodyJSON()["type"] as? String, "meal")
    }

    func testSetBodyCarriesPlanValuesForPRDetection() async throws {
        respond(#"{"isPR":true}"#)
        let ex = Exercise(id: "cp", name: "Chest", sets: 4, reps: 10, weight: 32, unit: "kg")
        let pr = try await api.saveSet(date: "d", dow: 0, ex: ex, setIndex: 1, reps: 12, weight: 38.75)
        XCTAssertTrue(pr)
        let b = t.bodyJSON()
        XCTAssertEqual([b["reps"] as? Int, b["setIndex"] as? Int, b["planReps"] as? Int], [12, 1, 10])
        XCTAssertEqual(b["weight"] as? Double, 38.75)
        XCTAssertEqual(b["planWeight"] as? Double, 32)
    }

    func testSaveWeightSendsNullToClear() async throws {
        respond("{}")
        try await api.saveWeight(date: "d", kg: nil)
        XCTAssertTrue(t.bodyJSON()["weight"] is NSNull)
        try await api.saveWeight(date: "d", kg: 80.4)
        XCTAssertEqual(t.bodyJSON()["weight"] as? Double, 80.4)
    }

    func testTodoUpdateOnlySendsGivenFields() async throws {
        respond("{}")
        try await api.updateTodo(id: 3, due: "")
        XCTAssertEqual(t.bodyJSON().keys.sorted(), ["due"])
        XCTAssertEqual(t.last.url?.path, "/api/todos/3")
        try await api.updateTodo(id: 3, sectionId: 7)
        XCTAssertEqual(t.bodyJSON() as? [String: Int], ["sectionId": 7])
    }

    // MARK: decoding real server responses

    func testDecodesRealResponses() async throws {
        respond(Fixtures.gymPlans)
        let plans = try await api.gymPlans()
        XCTAssertEqual(plans["Upper Push"]?.exercises.first?.name, "Chest Converging Press")
        XCTAssertEqual(plans["Upper Push"]?.exercises.first(where: { $0.id == "te" })?.weight, 38.75)

        respond(Fixtures.gymDay)
        let gym = try await api.gym(date: "d")
        XCTAssertFalse(gym.sets.isEmpty)
        XCTAssertTrue(gym.sets.values.contains { $0.isPR })

        respond(Fixtures.checks)
        let checks = try await api.checks(date: "d")
        XCTAssertEqual(checks.count, 26)
        XCTAssertTrue(checks.values.allSatisfy(\.done))

        respond(Fixtures.todos)
        let todos = try await api.todos()
        XCTAssertEqual(todos.count, 3)
        XCTAssertEqual(todos.first { $0.title == "Call plumber" }?.priority, "high")

        respond(Fixtures.weightHistory)
        let history = try await api.weightHistory(from: "d")
        XCTAssertEqual(history.count, 15)

        respond(Fixtures.log)
        let log = try await api.log(weekStart: "d")
        XCTAssertFalse(log.isEmpty)
        XCTAssertTrue(log.contains { $0.type == "pr" })
        XCTAssertTrue(log.filter(\.isGym).allSatisfy { $0.type == "gym" || $0.type == "pr" })
    }

    func testDecodesRealStats() async throws {
        respond(Fixtures.stats)
        let s = try await api.stats(days: 14)
        XCTAssertEqual(s.workouts.byWeek.count, 8)
        XCTAssertGreaterThan(s.workouts.streak, 0)
        XCTAssertGreaterThan(s.strength.prs, 0)
        XCTAssertEqual(s.consistency.byWeekday.count, 7)
        XCTAssertEqual(s.water.target, 10)
        XCTAssertNotNil(s.weight.latest)
        XCTAssertGreaterThanOrEqual(s.weight.series.count, 2)
    }

    func testStatsDecodeLeniently() throws {
        let s = try decode(Stats.self, "{}")
        XCTAssertEqual(s.workouts.thisWeek, 0)
        XCTAssertTrue(s.weight.series.isEmpty)
    }

    func testBadmintonDaysAcceptBothServerFormats() async throws {
        respond(#"{"badmintonDays":[2,{"dow":4,"start":21,"dur":1}]}"#)
        let days = try await api.badmintonDays(weekStart: "d")
        XCTAssertEqual(days, [2, 4])
    }
}
