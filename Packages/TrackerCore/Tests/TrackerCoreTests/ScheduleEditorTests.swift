import XCTest
@testable import TrackerCore

final class ScheduleEditorTests: XCTestCase {
    let day = "2026-12-22"
    var blocks: [Block] = []

    override func setUpWithError() throws { blocks = try fixtureBlocks() }

    func id(_ titlePrefix: String) -> Int { blocks.first { $0.title.hasPrefix(titlePrefix) }!.serverID! }
    func create(_ steps: [ScheduleStep]) -> [BlockWrite] { steps.compactMap { if case .create(_, _, let w) = $0 { return w } else { return nil } } }
    func updates(_ steps: [ScheduleStep]) -> [Int: BlockWrite] {
        Dictionary(uniqueKeysWithValues: steps.compactMap { if case .update(let id, let w) = $0 { return (id, w) } else { return nil } })
    }
    func hasReorder(_ steps: [ScheduleStep]) -> Bool { steps.contains { if case .reorder = $0 { return true } else { return false } } }

    // MARK: add

    func testAddBlockInsideAnotherSplitsItAndResumesAfterwards() throws {
        // A 30-minute call at 3pm during the 1–6pm Work block.
        let op = PlanOp(.addBlock, date: day, time: "15:00", endTime: "15:30", title: "Call plumber", emoji: "📞")
        let steps = try ScheduleEditor.steps(for: op, blocks: blocks)

        let created = create(steps)
        XCTAssertEqual(created.count, 2)
        XCTAssertEqual(created[0].label, "3:00–3:30 PM")
        XCTAssertEqual(created[1].title, "Work (cont.)")
        XCTAssertEqual(created[1].time, "15:30")
        XCTAssertEqual(created[1].label, "3:30–6:00 PM")
        // The work block that was running now stops at 3pm; nothing else is touched.
        let work13 = id("Work") == blocks.first { $0.time == "10:00" }!.serverID! ? blocks.first { $0.time == "13:00" }!.serverID! : id("Work")
        XCTAssertEqual(updates(steps).keys.sorted(), [work13])
        XCTAssertEqual(updates(steps)[work13]?.label, "1:00–3:00 PM")
        XCTAssertTrue(hasReorder(steps))
    }

    func testResumeCanBeSwitchedOff() throws {
        let op = PlanOp(.addBlock, date: day, time: "15:00", endTime: "15:30", title: "Call", resume: false)
        XCTAssertEqual(create(try ScheduleEditor.steps(for: op, blocks: blocks)).count, 1)
    }

    func testAddWithoutAnEndRunsUntilTheNextBlock() throws {
        let op = PlanOp(.addBlock, date: day, time: "15:00", title: "Walk")
        let created = create(try ScheduleEditor.steps(for: op, blocks: blocks))
        XCTAssertEqual(created.count, 1)
        XCTAssertEqual(created[0].label, "3:00–6:00 PM")
    }

    func testAddingInAGapNeedsNoContinuationAndKeepsNeighboursAlone() throws {
        // Breakfast ends 9:50, Work starts 10:00. Put a 5-minute stretch at 9:52.
        let op = PlanOp(.addBlock, date: day, time: "09:52", endTime: "09:57", title: "Stretch")
        let steps = try ScheduleEditor.steps(for: op, blocks: blocks)
        XCTAssertEqual(create(steps).count, 1)
        XCTAssertTrue(updates(steps).isEmpty, "Breakfast still ends 9:50; Work still starts 10:00")
    }

    func testAddGeneratesIdsForItemsWithoutOne() throws {
        let op = PlanOp(.addBlock, date: day, time: "15:00", title: "Walk", items: [Item(id: "", label: "Walk 30 min"), Item(id: "keep", label: "x")])
        var n = 0
        let created = create(try ScheduleEditor.steps(for: op, blocks: blocks, newItemID: { n += 1; return "gen\(n)" }))
        XCTAssertEqual(created[0].items?.map(\.id), ["gen1", "keep"])
    }

    func testAddRejectsBadInput() {
        func fails(_ op: PlanOp, _ expected: ScheduleError, line: UInt = #line) {
            XCTAssertThrowsError(try ScheduleEditor.steps(for: op, blocks: blocks), line: line) { XCTAssertEqual($0 as? ScheduleError, expected, line: line) }
        }
        fails(PlanOp(.addBlock, date: day, title: "x"), .missing("time"))
        fails(PlanOp(.addBlock, date: day, time: "25:00", title: "x"), .invalidTime("25:00"))
        fails(PlanOp(.addBlock, date: day, time: "15:00"), .missing("title"))
        fails(PlanOp(.addBlock, title: "x"), .missing("date"))
        fails(PlanOp(.addBlock, date: day, time: "12:00", title: "x"), .timeTaken("Lunch"))
        fails(PlanOp(.addBlock, date: day, time: "15:00", endTime: "14:00", title: "x"), .endBeforeStart)
    }

    // MARK: update

    func testMovingTheGymKeepsItsLengthAndLeavesFreeTimeBehind() throws {
        // Gym is 6:50–7:35 (45 min). Move it to 5pm, inside the 1–6pm Work block.
        let op = PlanOp(.updateBlock, date: day, blockId: id("GYM"), time: "17:00")
        let steps = try ScheduleEditor.steps(for: op, blocks: blocks)
        let u = updates(steps)

        XCTAssertEqual(u[id("GYM")]?.time, "17:00")
        XCTAssertEqual(u[id("GYM")]?.label, "5:00–5:45 PM")
        XCTAssertNil(u[id("Morning")], "the Morning Routine still ends at 6:50; 6:50–7:35 becomes free time")
        let work13 = blocks.first { $0.time == "13:00" }!.serverID!
        XCTAssertEqual(u[work13]?.label, "1:00–5:00 PM")
        XCTAssertTrue(hasReorder(steps))
        XCTAssertTrue(create(steps).isEmpty)
    }

    func testRenameOnlyTouchesThatBlock() throws {
        let op = PlanOp(.updateBlock, date: day, blockId: id("Lunch"), title: "Big lunch", note: "Eat well")
        let steps = try ScheduleEditor.steps(for: op, blocks: blocks)
        XCTAssertEqual(updates(steps).keys.sorted(), [id("Lunch")])
        XCTAssertEqual(updates(steps)[id("Lunch")]?.title, "Big lunch")
        XCTAssertNil(updates(steps)[id("Lunch")]?.label, "label is unchanged when the time is")
        XCTAssertFalse(hasReorder(steps))
    }

    func testChangingAnEndTimeRelabelsTheBlock() throws {
        let op = PlanOp(.updateBlock, date: day, blockId: id("Lunch"), endTime: "12:30")
        let u = updates(try ScheduleEditor.steps(for: op, blocks: blocks))
        XCTAssertEqual(u[id("Lunch")]?.label, "12:00–12:30 PM")
    }

    func testUpdateErrors() {
        XCTAssertThrowsError(try ScheduleEditor.steps(for: PlanOp(.updateBlock, date: day, blockId: 999_999, title: "x"), blocks: blocks)) {
            XCTAssertEqual($0 as? ScheduleError, .blockNotFound(999_999))
        }
        XCTAssertThrowsError(try ScheduleEditor.steps(for: PlanOp(.updateBlock, date: day, blockId: id("GYM"), time: "07:35"), blocks: blocks)) {
            XCTAssertEqual($0 as? ScheduleError, .timeTaken("Sauna + Steam"))
        }
    }

    // MARK: delete

    func testDeletingABlockLeavesFreeTimeAndDoesNotStretchTheNeighbour() throws {
        let op = PlanOp(.deleteBlock, date: day, blockId: id("Lunch"))
        let steps = try ScheduleEditor.steps(for: op, blocks: blocks)
        XCTAssertEqual(steps, [.delete(id: id("Lunch"))])   // nothing else changes, not even the order
    }

    func testExtendingTheNeighbourIsAnExplicitSecondStep() throws {
        let work10 = blocks.first { $0.time == "10:00" }!.serverID!
        let after = blocks.filter { $0.title != "Lunch" }
        let op = PlanOp(.updateBlock, date: day, blockId: work10, endTime: "13:00")
        XCTAssertEqual(updates(try ScheduleEditor.steps(for: op, blocks: after))[work10]?.label, "10:00 AM–1:00 PM")
    }

    func testSleepBlocksCannotBeDeleted() {
        for sleep in blocks.filter({ $0.title == "Sleep" }) {
            XCTAssertThrowsError(try ScheduleEditor.steps(for: PlanOp(.deleteBlock, date: day, blockId: sleep.serverID), blocks: blocks)) {
                XCTAssertEqual($0 as? ScheduleError, .protectedBlock("Sleep"))
            }
        }
    }

    func testBookendLabelsAreNeverRewritten() throws {
        let ops = [PlanOp(.addBlock, date: day, time: "05:00", title: "Early"), PlanOp(.addBlock, date: day, time: "23:30", title: "Late")]
        for op in ops {
            let steps = try ScheduleEditor.steps(for: op, blocks: blocks)
            for s in steps { if case .update(_, let w) = s { XCTAssertNotEqual(w.title, "Sleep"); XCTAssertNotEqual(w.label, "11:30 PM–6:30 AM") } }
        }
    }

    func testNonBlockOpsProduceNoSteps() throws {
        XCTAssertEqual(try ScheduleEditor.steps(for: PlanOp(.addTodo, date: day, title: "x"), blocks: blocks), [])
    }
}
