import XCTest
@testable import TrackerCore

final class TimeAndDatesTests: XCTestCase {
    func testParsesTheTimeFormatsTheServerUses() {
        XCTAssertEqual(TimeOfDay("6:30")?.minutes, 390)       // not zero-padded
        XCTAssertEqual(TimeOfDay("06:30")?.minutes, 390)
        XCTAssertEqual(TimeOfDay("13:00")?.minutes, 780)
        XCTAssertEqual(TimeOfDay("00:00")?.minutes, 0)
        XCTAssertEqual(TimeOfDay("24:00")?.minutes, 1440)
    }

    func testRejectsBadTimes() {
        for bad in ["", "7", "ab", "24:30", "12:60", "-1:00", "25:00", "6:5x", "6:30:00"] {
            XCTAssertNil(TimeOfDay(bad), bad)
        }
    }

    func testDisplayAndHHMM() {
        XCTAssertEqual(TimeOfDay("6:30")!.hhmm, "06:30")
        XCTAssertEqual(TimeOfDay("6:30")!.display, "6:30 AM")
        XCTAssertEqual(TimeOfDay("12:00")!.display, "12:00 PM")
        XCTAssertEqual(TimeOfDay("0:00")!.display, "12:00 AM")
        XCTAssertEqual(TimeOfDay("24:00")!.display, "12:00 AM")
        XCTAssertEqual(TimeOfDay("13:05")!.display, "1:05 PM")
    }

    func testLabelStyleMatchesTheServerTemplate() {
        func label(_ a: String, _ b: String) -> String { TimeOfDay.label(from: TimeOfDay(a)!, to: TimeOfDay(b)!) }
        XCTAssertEqual(label("6:30", "6:50"), "6:30–6:50 AM")
        XCTAssertEqual(label("10:00", "12:00"), "10:00 AM–12:00 PM")
        XCTAssertEqual(label("12:00", "13:00"), "12:00–1:00 PM")
        XCTAssertEqual(label("13:00", "18:00"), "1:00–6:00 PM")
        XCTAssertEqual(label("22:00", "23:00"), "10:00–11:00 PM")
        XCTAssertEqual(label("23:00", "24:00"), "11:00 PM–12:00 AM")
    }

    /// The strongest check: our label rule reproduces every label in a real server-generated day.
    func testLabelRuleReproducesEveryRealServerLabel() throws {
        let sorted = ScheduleMath.sorted(try fixtureBlocks())
        let ends = ScheduleMath.endMinutes(sorted)
        for (b, end) in zip(sorted, ends) where b.isScheduled {
            XCTAssertEqual(TimeOfDay.label(from: b.start, to: TimeOfDay(minutes: end)), b.label, b.title)
        }
    }

    func testTimeOfDayCodable() throws {
        let data = try JSONEncoder().encode(["t": TimeOfDay("6:30")!])
        XCTAssertEqual(String(data: data, encoding: .utf8), #"{"t":"06:30"}"#)
        XCTAssertThrowsError(try JSONDecoder().decode([String: TimeOfDay].self, from: Data(#"{"t":"nope"}"#.utf8)))
    }

    // MARK: DateKey

    func testDayOfWeekIsMondayZero() {
        XCTAssertEqual(DateKey.dow("2026-12-21", calendar: london), 0)
        XCTAssertEqual(DateKey.dow("2026-12-24", calendar: london), 3)
        XCTAssertEqual(DateKey.dow("2026-12-27", calendar: london), 6)
    }

    func testWeekStartAndAddingDaysCrossMonthAndYear() {
        XCTAssertEqual(DateKey.weekStart(of: "2026-12-27", calendar: london), "2026-12-21")
        XCTAssertEqual(DateKey.weekStart(of: "2027-01-01", calendar: london), "2026-12-28")
        XCTAssertEqual(DateKey.adding(days: 3, to: "2026-12-30", calendar: london), "2027-01-02")
        XCTAssertEqual(DateKey.adding(days: -1, to: "2026-03-01", calendar: london), "2026-02-28")
    }

    func testStringAndDateRoundTrip() {
        let d = at("2026-12-22", "23:59")
        XCTAssertEqual(DateKey.string(from: d, calendar: london), "2026-12-22")
        XCTAssertEqual(DateKey.date(from: "2026-12-22", calendar: london), at("2026-12-22", "00:00"))
        XCTAssertNil(DateKey.date(from: "nope", calendar: london))
        XCTAssertTrue(DateKey.isValid("2026-01-05"))
        XCTAssertFalse(DateKey.isValid("friday"))
    }

    /// Clocks change in March: "07:00" must still be 7am local on that day.
    func testScheduleTimesFollowTheLocalClockAcrossDST() {
        let d = at("2027-03-28", "07:00")   // UK clocks go forward on this date
        XCTAssertEqual(london.component(.hour, from: d), 7)
    }
}
