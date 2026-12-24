import XCTest
@testable import TrackerCore

/// Runs plan operations through the real client + applier against an in-memory copy of the server's
/// schedule endpoints, then checks the server's own view of the day.
final class PlanApplierTests: XCTestCase {
    let day = "2026-12-25"
    var server: FakeServer!
    var applier: PlanApplier!

    override func setUpWithError() throws {
        var blocks = try fixtureBlocks()
        for i in blocks.indices { blocks[i].serverID = 100 + i }   // fresh ids for this day
        server = FakeServer(date: day, blocks: blocks)
        applier = PlanApplier(api: TrackerAPI(baseURL: "https://x.test", apiKey: "k", transport: server)!)
    }

    var blocks: [Block] { server.blocks(day) }
    func block(_ prefix: String) -> Block { blocks.first { $0.title.hasPrefix(prefix) }! }

    /// What the app relies on: the server's order (by position) is the same as time order.
    func assertConsistent(_ line: UInt = #line) {
        let times = blocks.map { $0.start.minutes }
        XCTAssertEqual(times, times.sorted(), "server order must match time order", line: line)
        for b in blocks where b.isScheduled {
            XCTAssertNotNil(TimeOfDay.parseLabel(b.label), "label for \(b.title): \(b.label)", line: line)
        }
        // Every real block's label starts when the block does.
        for b in blocks where b.isScheduled { XCTAssertEqual(TimeOfDay.parseLabel(b.label)?.start, b.start, b.title, line: line) }
    }

    func testAddingACallInsideWorkSplitsAndResumes() async throws {
        let r = await applier.apply([PlanOp(.addBlock, date: day, time: "15:00", endTime: "15:30", title: "Call plumber", emoji: "📞")])
        XCTAssertEqual(r, [OpResult(index: 0, ok: true)])
        assertConsistent()
        XCTAssertEqual(block("Call plumber").label, "3:00–3:30 PM")
        XCTAssertEqual(block("Work (cont.)").label, "3:30–6:00 PM")
        XCTAssertEqual(blocks.first { $0.time == "13:00" }?.label, "1:00–3:00 PM")
        let order = blocks.map(\.title)
        XCTAssertLessThan(order.firstIndex(of: "Call plumber")!, order.firstIndex(of: "Work (cont.)")!)
        XCTAssertLessThan(order.firstIndex(of: "Work (cont.)")!, order.firstIndex(of: "Side project")!)

        // The day the app will draw: the call is current at 3:10, work resumes at 3:30.
        let plan = DayPlan(date: day, blocks: blocks, calendar: london)
        XCTAssertEqual(plan.current(at: at(day, "15:10"))?.block.title, "Call plumber")
        XCTAssertEqual(plan.current(at: at(day, "15:40"))?.block.title, "Work (cont.)")
    }

    func testMovingTheGymToTheEveningKeepsTheDayConsistent() async throws {
        let gym = block("GYM")
        let r = await applier.apply([PlanOp(.updateBlock, date: day, blockId: gym.serverID, time: "17:00")])
        XCTAssertTrue(r[0].ok, r[0].error ?? "")
        assertConsistent()
        XCTAssertEqual(block("GYM").label, "5:00–5:45 PM")
        XCTAssertEqual(blocks.first { $0.time == "13:00" }?.label, "1:00–5:00 PM")
        XCTAssertEqual(block("Morning").label, "6:30–6:50 AM")
    }

    func testSeveralOpsInOneProposalInOrder() async throws {
        let ops = [
            PlanOp(.addBlock, date: day, time: "15:00", endTime: "15:30", title: "Call"),
            PlanOp(.updateBlock, date: day, blockId: block("Lunch").serverID, time: "12:30"),
            PlanOp(.deleteBlock, date: day, blockId: block("Sauna").serverID),
            PlanOp(.addTodo, title: "Buy milk", due: day),
        ]
        let r = await applier.apply(ops)
        XCTAssertEqual(r.map(\.ok), [true, true, true, true], r.compactMap(\.error).joined(separator: "; "))
        assertConsistent()
        XCTAssertEqual(block("Lunch").time, "12:30")
        XCTAssertFalse(blocks.contains { $0.title.hasPrefix("Sauna") })
        XCTAssertEqual(server.todos.map(\.title), ["Buy milk"])
    }

    func testAFailedOpDoesNotStopTheRest() async throws {
        let ops = [
            PlanOp(.addBlock, date: day, time: "12:00", title: "Clash"),          // Lunch already starts at 12:00
            PlanOp(.addTodo, title: "Still happens"),
            PlanOp(.deleteBlock, date: day, blockId: 424_242),
            PlanOp(.updateTodo, todoId: nil, title: "no id"),
        ]
        let r = await applier.apply(ops)
        XCTAssertEqual(r.map(\.ok), [false, true, false, false])
        XCTAssertEqual(r[0].error, "Lunch already starts at that time")
        XCTAssertEqual(r[2].error, "Block 424242 was not found on that day")
        XCTAssertEqual(server.todos.count, 1)
        assertConsistent()
    }

    func testRepeatedEditsStayConsistent() async throws {
        let ops: [PlanOp] = [
            PlanOp(.addBlock, date: day, time: "15:00", title: "A"),
            PlanOp(.addBlock, date: day, time: "16:00", title: "B"),
            PlanOp(.addBlock, date: day, time: "14:00", endTime: "14:20", title: "C"),
        ]
        for op in ops {
            let r = await applier.apply([op])
            XCTAssertTrue(r[0].ok, r[0].error ?? "")
            assertConsistent()
        }
        let r = await applier.apply([PlanOp(.deleteBlock, date: day, blockId: block("A").serverID)])
        XCTAssertTrue(r[0].ok)
        assertConsistent()
    }

    func testGymOpsNeedTheServer() async throws {
        let r = await applier.apply([PlanOp(.updateExercise, gymKey: "Upper Push", exerciseId: "cp", weight: 35)])
        XCTAssertFalse(r[0].ok)
    }

    func testTodoOps() async throws {
        _ = await applier.apply([PlanOp(.addTodo, title: "Call plumber", due: day, priority: "high")])
        let id = server.todos[0].id
        let r = await applier.apply([PlanOp(.updateTodo, todoId: id, due: ""), PlanOp(.completeTodo, todoId: id), PlanOp(.deleteTodo, todoId: id)])
        XCTAssertEqual(r.map(\.ok), [true, true, true])
        XCTAssertTrue(server.todos.isEmpty)
    }

    func testTodoOpsCarryTheSection() async throws {
        _ = await applier.apply([PlanOp(.addTodo, title: "Eggs", sectionId: 4)])
        XCTAssertEqual(server.todos[0].sectionId, 4)
        _ = await applier.apply([PlanOp(.updateTodo, todoId: server.todos[0].id, sectionId: TodoSection.none)])
        XCTAssertNil(server.todos[0].sectionId)
    }
}
