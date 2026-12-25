import XCTest
@testable import TrackerCore

final class PlanOpRowTests: XCTestCase {
    let blocks = [block(1, "07:20", "Gym", end: "09:00"), block(2, "20:00", "Dinner")]
    private func rows(_ ops: PlanOp...) -> [PlanOpRow] { PlanOpRow.rows(for: ops, blocks: { $0 == "d" ? self.blocks : [] }) }

    func testAMovedBlockShowsOldAndNewTime() {
        XCTAssertEqual(rows(PlanOp(.updateBlock, summary: "s", date: "d", blockId: 1, time: "18:00")),
                       [PlanOpRow(emoji: "🗓️", title: "Gym", old: "7:20 AM", new: "6:00 PM")])
        XCTAssertEqual(rows(PlanOp(.updateBlock, summary: "s", date: "d", blockId: 1, time: "11:30", endTime: "12:15"))[0].new, "11:30 AM–12:15 PM")
        XCTAssertEqual(rows(PlanOp(.updateBlock, summary: "s", date: "d", blockId: 1, endTime: "08:30"))[0],
                       PlanOpRow(emoji: "🗓️", title: "Gym", old: "7:20–9:00 AM", new: "7:20–8:30 AM"))
    }

    func testTheSentenceIsKeptWhenTimesDoNotSayEverything() {
        let full = PlanOpRow(emoji: "🗓️", title: "s")
        XCTAssertEqual(rows(PlanOp(.updateBlock, summary: "s", date: "d", blockId: 1, time: "18:00", title: "Swim")), [full])
        XCTAssertEqual(rows(PlanOp(.updateBlock, summary: "s", date: "d", blockId: 2, endTime: "21:00")), [full], "its old end isn't known")
        XCTAssertEqual(rows(PlanOp(.updateBlock, summary: "s", date: "other", blockId: 1, time: "18:00")), [full])
    }

    func testASecondChangeToABlockDoesNotShowAnOldTimeItNoLongerHas() {
        let r = rows(PlanOp(.updateBlock, date: "d", blockId: 1, time: "18:00"), PlanOp(.updateBlock, summary: "s", date: "d", blockId: 1, time: "19:00"))
        XCTAssertEqual(r[0].new, "6:00 PM")
        XCTAssertEqual(r[1], PlanOpRow(emoji: "🗓️", title: "s"))
    }

    func testNewAndRemovedBlocksAndOtherChanges() {
        let r = rows(PlanOp(.addBlock, date: "d", time: "15:00", endTime: "15:30", title: "Call", emoji: "📞"),
                     PlanOp(.deleteBlock, date: "d", blockId: 2),
                     PlanOp(.addTodo, summary: "Add to-do “Milk”", title: "Milk"))
        XCTAssertEqual(r, [PlanOpRow(emoji: "📞", title: "Call", detail: "New · 3:00–3:30 PM"),
                           PlanOpRow(emoji: "🗓️", title: "Dinner", detail: "Removed · was 8:00 PM"),
                           PlanOpRow(emoji: "✅", title: "Add to-do “Milk”")])
    }
}
