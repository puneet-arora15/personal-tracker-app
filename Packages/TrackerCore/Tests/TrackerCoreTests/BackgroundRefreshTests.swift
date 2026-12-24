import XCTest
@testable import TrackerCore

final class BackgroundRefreshTests: XCTestCase {
    func testAsksToBeWokenAnHourFromNow() {
        let now = Date(timeIntervalSince1970: 1_000)
        XCTAssertEqual(BackgroundRefresh.earliestBegin(now: now), now.addingTimeInterval(3600))
    }

    func testReplanningKeepsSnoozedReminders() {
        let snoozed = BackgroundRefresh.snoozePrefix + "A1"
        XCTAssertEqual(BackgroundRefresh.obsolete(pending: [snoozed, "blk|2026-12-24|7", "review|2026-12-24"], planned: []),
                       ["blk|2026-12-24|7", "review|2026-12-24"])
    }

    func testOnlyNotificationsMissingFromTheNewPlanAreObsolete() {
        XCTAssertEqual(BackgroundRefresh.obsolete(pending: ["blk|2026-12-24|7", "blk|2026-12-24|8", "test"],
                                                  planned: ["blk|2026-12-24|7", "blk|2026-12-24|9"]),
                       ["blk|2026-12-24|8", "test"])
    }

    func testDaysThatCouldNotBeLoadedKeepTheirNotifications() {
        XCTAssertEqual(BackgroundRefresh.obsolete(pending: ["blk|2026-12-24|7", "blk|2026-12-25|7", "review|2026-12-25"],
                                                  planned: [], unloadedDays: ["2026-12-25"]),
                       ["blk|2026-12-24|7"])
    }

    func testPlannerIDsCarryTheirDay() {
        let blocks = [Block(serverID: 7, time: "10:00", endTime: "13:00", title: "Work")]
        let day = NotificationDay(plan: DayPlan(date: "2026-12-24", blocks: blocks), checks: [:])
        let planned = NotificationPlanner.plan(days: [day], now: DateKey.instant("2026-12-24", minutes: 0), settings: NotificationSettings())
        XCTAssertEqual(planned.map(\.kind), [.blockStart, .dayReview])
        XCTAssertEqual(planned.map { PlannedNotification.day(ofID: $0.id) }, ["2026-12-24", "2026-12-24"])
    }

    func testOpeningOnANewDayMovesOnFromTheOldToday() {
        XCTAssertEqual(DateKey.dayToShow(selected: "2026-12-24", lastToday: "2026-12-24", today: "2026-12-25"), "2026-12-25")
        XCTAssertEqual(DateKey.dayToShow(selected: "2026-12-20", lastToday: "2026-12-24", today: "2026-12-25"), "2026-12-20")
        XCTAssertEqual(DateKey.dayToShow(selected: "2026-12-26", lastToday: "2026-12-24", today: "2026-12-24"), "2026-12-26")
    }
}
