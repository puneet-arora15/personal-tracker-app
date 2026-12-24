import XCTest
@testable import TrackerCore

/// Ground truth for the backend: each case is a day, an operation, and exactly what the day must look like
/// afterwards (or the error). `docs/schedule-editor-vectors.json` is generated from this implementation.
///   EXPORT_VECTORS=1 swift test --filter VectorTests     regenerates the file
/// Without that variable the test fails if the file no longer matches the code.
final class VectorTests: XCTestCase {
    let day = "2026-12-25"

    struct Case { var name: String; var note: String; var op: (inout [String: Int]) -> PlanOp }

    func ids(_ blocks: [Block]) -> [String: Int] {
        Dictionary(blocks.map { ($0.title, $0.serverID!) }, uniquingKeysWith: { first, _ in first })
    }

    func vectors() async throws -> [[String: Any]] {
        var base = try fixtureBlocks()
        for i in base.indices { base[i].serverID = 100 + i }
        let id = ids(base)

        let cases: [(String, String, PlanOp)] = [
            ("add inside a block resumes it afterwards", "A call at 15:00–15:30 lands inside the 13:00 Work block: the call is created, a '(cont.)' block resumes Work at 15:30, and Work is shortened to end at 15:00.",
             PlanOp(.addBlock, date: day, time: "15:00", endTime: "15:30", title: "Call plumber", emoji: "📞")),
            ("add inside a block with resume=false", "No continuation block is created; 15:30–18:00 becomes free time.",
             PlanOp(.addBlock, date: day, time: "15:00", endTime: "15:30", title: "Call", resume: false)),
            ("add with no end time", "Runs until the next block starts (18:00).",
             PlanOp(.addBlock, date: day, time: "15:00", title: "Walk")),
            ("add into a gap", "Breakfast ends 9:50 and Work starts 10:00: a block inside the gap changes nothing else.",
             PlanOp(.addBlock, date: day, time: "09:52", endTime: "09:57", title: "Stretch")),
            ("move the gym to the evening", "Moving keeps the block's length (45 min). The block it lands inside is cut short; the gap it leaves behind stays free.",
             PlanOp(.updateBlock, date: day, blockId: id["GYM — Upper Pull"] ?? id.first { $0.key.hasPrefix("GYM") }!.value, time: "17:00")),
            ("rename a block", "Only the title changes; no relabelling, no reorder.",
             PlanOp(.updateBlock, date: day, blockId: id["Lunch"], title: "Big lunch")),
            ("shorten a block with an end time", "An explicit endTime rewrites the label.",
             PlanOp(.updateBlock, date: day, blockId: id["Lunch"], endTime: "12:30")),
            ("delete a block leaves free time", "Neighbours are NOT stretched into the gap.",
             PlanOp(.deleteBlock, date: day, blockId: id["Lunch"])),
            ("error: start time already taken", "Another block already starts at 12:00.",
             PlanOp(.addBlock, date: day, time: "12:00", title: "Clash")),
            ("error: invalid time", "", PlanOp(.addBlock, date: day, time: "25:00", title: "x")),
            ("error: end before start", "", PlanOp(.addBlock, date: day, time: "15:00", endTime: "14:00", title: "x")),
            ("error: block not found", "", PlanOp(.updateBlock, date: day, blockId: 999_999, title: "x")),
            ("error: sleep cannot be deleted", "Both Sleep blocks (00:00 and 24:00) are protected.",
             PlanOp(.deleteBlock, date: day, blockId: base.first { $0.isBookend }!.serverID)),
        ]

        var out: [[String: Any]] = []
        for (name, note, op) in cases {
            let server = FakeServer(date: day, blocks: base)
            let applier = PlanApplier(api: TrackerAPI(baseURL: "https://x.test", apiKey: "k", transport: server)!)
            let result = await applier.apply([op]).first!
            var c: [String: Any] = ["name": name, "date": day, "op": try json(op)]
            if !note.isEmpty { c["note"] = note }
            if result.ok {
                c["expect"] = ["ok": true, "blocks": server.blocks(day).map { b -> [String: Any] in
                    var d: [String: Any] = ["time": b.start.hhmm, "label": b.label, "title": b.title]
                    if b.serverID! < 1000 { d["id"] = b.serverID! }   // created blocks get server-assigned ids
                    return d
                }] as [String: Any]
            } else {
                c["expect"] = ["ok": false, "error": result.error ?? ""] as [String: Any]
            }
            out.append(c)
        }
        return [["inputBlocks": try base.map { try json($0) }, "cases": out]]
    }

    func json<T: Encodable>(_ v: T) throws -> Any { try JSONSerialization.jsonObject(with: JSONEncoder().encode(v)) }

    func render() async throws -> String {
        let obj = try await vectors()[0]
        let data = try JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        return String(data: data, encoding: .utf8)! + "\n"
    }

    func testVectorsMatchTheFileInDocs() async throws {
        let path = "../../docs/schedule-editor-vectors.json"
        let fresh = try await render()
        if ProcessInfo.processInfo.environment["EXPORT_VECTORS"] != nil {
            try fresh.write(toFile: path, atomically: true, encoding: .utf8)
            return
        }
        let existing = try String(contentsOfFile: path, encoding: .utf8)
        XCTAssertEqual(existing, fresh, "docs/schedule-editor-vectors.json is stale: run EXPORT_VECTORS=1 swift test --filter VectorTests")
    }

    func testEveryVectorHasAnExpectation() async throws {
        let obj = try await vectors()[0]
        let cases = obj["cases"] as! [[String: Any]]
        XCTAssertEqual(cases.count, 13)
        XCTAssertTrue(cases.allSatisfy { $0["expect"] != nil })
        let errors = cases.filter { ($0["expect"] as! [String: Any])["ok"] as? Bool == false }
        XCTAssertEqual(errors.count, 5)
    }
}
