import XCTest
@testable import TrackerCore

final class RestStateTests: XCTestCase {
    let start = at("2026-12-22", "07:00")

    func testRunsForItsLengthThenIsOver() {
        let r = RestState(label: "Chest Press", start: start, seconds: 90)
        XCTAssertEqual(r.end, start.addingTimeInterval(90))
        XCTAssertFalse(r.isOver(at: start))
        XCTAssertFalse(r.isOver(at: start.addingTimeInterval(89)))
        XCTAssertTrue(r.isOver(at: start.addingTimeInterval(90)))
    }

    func testAlwaysEndsAfterItStarts() {
        XCTAssertGreaterThan(RestState(label: "x", start: start, seconds: 0).end, start, "the countdown range must run forwards")
    }

    func testRoundTripsThroughJSON() throws {
        let r = RestState(label: "Chest Press", start: start, seconds: 90)
        XCTAssertEqual(try JSONDecoder().decode(RestState.self, from: JSONEncoder().encode(r)), r)
    }
}
