import XCTest
@testable import TrackerCore

final class BackgroundRefreshTests: XCTestCase {
    func testAsksToBeWokenAnHourFromNow() {
        let now = Date(timeIntervalSince1970: 1_000)
        XCTAssertEqual(BackgroundRefresh.earliestBegin(now: now), now.addingTimeInterval(3600))
    }

    func testReplanningKeepsSnoozedReminders() {
        XCTAssertFalse(BackgroundRefresh.isReplannable(BackgroundRefresh.snoozePrefix + "A1"))
        XCTAssertTrue(BackgroundRefresh.isReplannable("blk|2026-12-24|7"))
        XCTAssertTrue(BackgroundRefresh.isReplannable("review|2026-12-24"))
    }
}
