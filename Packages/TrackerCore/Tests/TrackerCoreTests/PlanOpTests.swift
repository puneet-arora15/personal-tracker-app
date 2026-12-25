import XCTest
@testable import TrackerCore

final class PlanOpTests: XCTestCase {
    /// The exact JSON the backend README promises from POST /api/plan/chat.
    let chatJSON = #"""
    {
      "reply": "I moved the gym to the evening and added a call.",
      "proposalId": "p_123",
      "ops": [
        {"op":"update_block","date":"2026-12-25","blockId":188,"time":"17:00","summary":"Move Gym from 6:50 AM to 5:00 PM"},
        {"op":"add_block","date":"2026-12-25","time":"15:00","endTime":"15:30","title":"Call plumber","emoji":"📞",
         "items":[{"id":"","label":"Call plumber","type":"task"}]},
        {"op":"delete_block","date":"2026-12-25","blockId":190},
        {"op":"regenerate_day","date":"2026-12-26"},
        {"op":"add_todo","title":"Renew insurance","due":"2026-12-30","priority":"high"},
        {"op":"update_todo","todoId":3,"due":""},
        {"op":"complete_todo","todoId":4},
        {"op":"delete_todo","todoId":5}
      ]
    }
    """#

    func testDecodesTheDocumentedChatResponse() throws {
        let r = try decode(PlanChatResponse.self, chatJSON)
        XCTAssertEqual(r.proposalId, "p_123")
        XCTAssertEqual(r.ops.map(\.op), [.updateBlock, .addBlock, .deleteBlock, .regenerateDay, .addTodo, .updateTodo, .completeTodo, .deleteTodo])
        XCTAssertEqual(r.ops[1].items?.first?.label, "Call plumber")
        XCTAssertEqual(r.ops[5].due, "")
        XCTAssertEqual(r.ops.filter(\.touchesSchedule).count, 4)
    }

    func testGymOpsDecodeAndAreKeptApartFromTodos() throws {
        let r = try decode(PlanChatResponse.self, #"{"reply":"ok","ops":[{"op":"update_exercise","gymKey":"Upper Push","exerciseId":"cp","weight":38.75},{"op":"add_exercise","gymKey":"Upper Pull","title":"Face Pull","sets":3,"reps":12},{"op":"remove_exercise","gymKey":"Upper Push","exerciseId":"pf"}]}"#)
        XCTAssertEqual(r.ops.map(\.op), [.updateExercise, .addExercise, .removeExercise])
        XCTAssertEqual(r.ops[0].weight, 38.75)
        XCTAssertTrue(r.ops.allSatisfy { $0.touchesGymPlan && !$0.touchesSchedule && !$0.touchesTodos })
        XCTAssertTrue(PlanOp(.addTodo, title: "x").touchesTodos)
        XCTAssertEqual(r.ops[1].describe(), "Add Face Pull to Upper Pull")
        let sent = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(r.ops[0])) as? [String: Any])
        XCTAssertEqual(sent["gymKey"] as? String, "Upper Push")
        XCTAssertNil(sent["position"])
    }

    func testWeeklyOpsDecodeAndAreKeptApart() throws {
        let r = try decode(PlanChatResponse.self, #"{"reply":"ok","ops":[{"op":"update_weekly_block","days":["tue","thu"],"blockKey":"gym","time":"17:00"},{"op":"add_weekly_block","days":["mon"],"time":"15:00","title":"Walk"},{"op":"remove_weekly_block","days":["mon"],"blockKey":"lunch"},{"op":"reset_weekly_days","days":["sun"]}]}"#)
        XCTAssertEqual(r.ops.map(\.op), [.updateWeekly, .addWeekly, .removeWeekly, .resetWeekly])
        XCTAssertTrue(r.ops.allSatisfy { $0.touchesWeek && !$0.touchesSchedule && !$0.touchesTodos && !$0.touchesGymPlan })
        XCTAssertEqual(r.ops[0].describe(), "Every Tue, Thu: change gym")
        let a = try decode(PlanApplyResponse.self, #"{"results":[{"index":0,"ok":true,"note":"Not changed on 2026-12-29"}]}"#)
        XCTAssertEqual(a.results[0].note, "Not changed on 2026-12-29")
    }

    func testChatRequestSaysWhichOpsTheAppCanRead() throws {
        let data = try JSONEncoder().encode(PlanChatRequest(message: "x", date: "d", today: "d", timezone: "UTC"))
        let obj = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(obj["supports"] as? [String], ["gym-ops", "week-ops", "todo-sections", "sleep-ops", "plan-rules"])
    }

    func testMissingOpsAndReplyDecodeAsEmpty() throws {
        let r = try decode(PlanChatResponse.self, "{}")
        XCTAssertEqual(r.reply, "")
        XCTAssertTrue(r.ops.isEmpty)
    }

    func testUnknownOpKindIsRejectedNotIgnored() {
        XCTAssertThrowsError(try decode(PlanChatResponse.self, #"{"reply":"x","ops":[{"op":"teleport"}]}"#))
    }

    func testEncodesWithSnakeCaseOpAndNoLocalID() throws {
        let data = try JSONEncoder().encode(PlanOp(.addBlock, date: "2026-12-25", time: "15:00", title: "x"))
        let obj = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(obj["op"] as? String, "add_block")
        XCTAssertNil(obj["id"])
        XCTAssertNil(obj["blockId"])
    }

    func testApplyResponseFailures() throws {
        let r = try decode(PlanApplyResponse.self, #"{"results":[{"index":0,"ok":true},{"index":1,"ok":false,"error":"Lunch already starts at that time"}],"undo":[{"op":"delete_block","date":"2026-12-25","blockId":9}]}"#)
        XCTAssertEqual(r.failures.map(\.index), [1])
        XCTAssertEqual(r.undo?.count, 1)
    }

    func testAFailedRequestFailsEveryOpAndSaysWhenItMayHaveBeenSaved() {
        let ops = [PlanOp(.addTodo, title: "a"), PlanOp(.addTodo, title: "b")]
        let refused = OpResult.allFailed(ops, APIError.server("at most 30 ops per request", status: 400))
        XCTAssertEqual(refused, [0, 1].map { OpResult(index: $0, ok: false, error: "at most 30 ops per request") })
        let noAnswer = OpResult.allFailed(ops, APIError.timeout)
        XCTAssertEqual(noAnswer[1].error, "The server did not respond. Check whether this was saved before you try again.")
    }

    func testDescribeUsesTheServerSummaryOrBuildsOne() throws {
        let blocks = try fixtureBlocks(), gym = blocks.first { $0.isGym }!
        XCTAssertEqual(PlanOp(.deleteBlock, summary: "Drop lunch").describe(), "Drop lunch")
        XCTAssertEqual(PlanOp(.addBlock, date: "d", time: "15:00", endTime: "15:30", title: "Call").describe(), "Add Call 3:00 PM–3:30 PM")
        XCTAssertEqual(PlanOp(.addBlock, date: "d", time: "15:00", title: "Walk").describe(), "Add Walk at 3:00 PM")
        XCTAssertEqual(PlanOp(.updateBlock, date: "d", blockId: gym.serverID, time: "17:00").describe(blocks: blocks), "Change \(gym.title): start 5:00 PM")
        XCTAssertEqual(PlanOp(.deleteBlock, date: "d", blockId: gym.serverID).describe(blocks: blocks), "Remove \(gym.title)")
        let todos = [Todo(id: 3, title: "Call plumber")]
        XCTAssertEqual(PlanOp(.completeTodo, todoId: 3).describe(todos: todos), "Complete “Call plumber”")
    }

    func testRuleOpsReachTheServerAndReloadOnlyTheRules() throws {
        let op = try decode(PlanOp.self, #"{"op":"update_rule","ruleId":4,"text":"Leave 2 hours after dinner"}"#)
        XCTAssertTrue(op.touchesRules)
        XCTAssertFalse(op.touchesTodos || op.touchesSchedule || op.touchesWeek || op.touchesGymPlan)
        XCTAssertEqual(op.describe(), "Change rule to: Leave 2 hours after dinner")
        let sent = try decode(PlanOp.self, String(decoding: JSONEncoder().encode(op), as: UTF8.self))
        XCTAssertEqual(sent.ruleId, 4)
        XCTAssertEqual(sent.text, "Leave 2 hours after dinner")
    }

    func testARuleIsSavedAsOneLine() {
        XCTAssertEqual(PlanRule.clean("  Leave 90 minutes\n before the gym "), "Leave 90 minutes before the gym")
        XCTAssertNil(PlanRule.clean(" \n "))
        XCTAssertNil(PlanRule.clean(String(repeating: "x", count: 301)))
    }

    func testSleepOpsKeepTheirBlocksOnTheWayBackToTheServer() throws {
        let json = #"{"op":"set_weekly_sleep","days":["mon"],"wakeTime":"07:00","bedtime":"23:00","blocks":[{"blockKey":"gym","time":"07:20","endTime":"08:05"}],"summary":"Every Monday: wake up at 7:00 AM"}"#
        let op = try decode(PlanOp.self, json)
        XCTAssertTrue(op.touchesWeek)
        XCTAssertFalse(op.touchesTodos)
        let sent = try decode(PlanOp.self, String(decoding: JSONEncoder().encode(op), as: UTF8.self))
        XCTAssertEqual(sent.blocks, [PlanOp.BlockTime(blockKey: "gym", time: "07:20", endTime: "08:05")])
        XCTAssertEqual([sent.wakeTime, sent.bedtime], ["07:00", "23:00"])

        let day = PlanOp(.setSleep, date: "2026-12-26", wakeTime: "07:00", bedtime: "23:00")
        XCTAssertTrue(day.touchesSchedule)
        XCTAssertEqual(day.describe(), "Sleep: wake up at 7:00 AM, in bed by 11:00 PM")
    }
}
