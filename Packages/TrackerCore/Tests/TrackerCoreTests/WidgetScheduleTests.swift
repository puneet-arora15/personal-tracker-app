import XCTest
@testable import TrackerCore

final class WidgetScheduleTests: XCTestCase {
    let d1 = "2026-12-22", d2 = "2026-12-23", d3 = "2026-12-24"

    let blocks = [block(1, "00:00", "Sleep", end: "06:30", bookend: true), block(2, "06:30", "Gym", end: "08:00"),
                  block(3, "09:00", "Work", end: "17:00"), block(4, "17:00", "Dinner", end: "24:00"), block(5, "24:00", "Sleep")]

    func schedule(_ dates: String...) -> WidgetSchedule {
        WidgetSchedule(days: dates.map { .init(date: $0, blocks: blocks) }, calendar: london)
    }
    func moment(_ day: String, _ time: String, in s: WidgetSchedule) throws -> WidgetMoment {
        try XCTUnwrap(s.moments(from: at(day, time), calendar: london).first)
    }

    func testShowsTheRunningBlockAndTheOneAfter() throws {
        let m = try moment(d1, "07:00", in: schedule(d1))
        XCTAssertEqual(m.now, .init(title: "Gym", start: at(d1, "06:30"), end: at(d1, "08:00")))
        XCTAssertEqual(m.next?.title, "Work")
    }

    func testAGapIsFreeTimeUntilTheNextBlock() throws {
        let m = try moment(d1, "08:00", in: schedule(d1))
        XCTAssertNil(m.now)
        XCTAssertFalse(m.isMissing)
        XCTAssertEqual(m.next?.start, at(d1, "09:00"))
    }

    func testSleepFollowsTheEveningAndRunsAcrossMidnight() throws {
        let s = schedule(d1, d2)
        let evening = try moment(d1, "23:00", in: s)
        XCTAssertEqual(evening.next?.title, "Sleep")
        XCTAssertEqual(evening.next?.start, at(d2, "00:00"))
        let night = try moment(d2, "00:00", in: s)
        XCTAssertEqual(night.now?.title, "Sleep")
        XCTAssertEqual(night.now?.end, at(d2, "06:30"))
        XCTAssertEqual(night.next?.title, "Gym")
    }

    func testMomentsCoverEveryChangeThenSayTheScheduleRanOut() {
        let m = schedule(d1).moments(from: at(d1, "07:00"), calendar: london)
        XCTAssertEqual(m.map(\.date), [at(d1, "07:00"), at(d1, "08:00"), at(d1, "09:00"), at(d1, "17:00"), at(d2, "00:00")])
        XCTAssertEqual(m.map(\.isMissing), [false, false, false, false, true])
    }

    func testOutsideTheScheduleIsMissingNotFree() {
        for (day, time) in [(d2, "00:00"), (d2, "10:00"), ("2026-12-21", "23:59")] {
            XCTAssertEqual(schedule(d1).moments(from: at(day, time), calendar: london).map(\.isMissing), [true], "\(day) \(time)")
        }
        XCTAssertEqual(WidgetSchedule(days: []).moments(from: at(d1, "10:00")).map(\.isMissing), [true])
    }

    func testStopsAtADayThatWasNotLoaded() {
        XCTAssertEqual(schedule(d1, d3).days.map(\.date), [d1])
    }

    func testDaysNotLoadedKeepWhatTheWidgetHad() {
        let new = [block(9, "10:00", "New")]
        func current(_ loaded: [String: [Block]], _ previous: WidgetSchedule?) -> WidgetSchedule? {
            WidgetSchedule.current(today: d1, loaded: loaded, previous: previous, calendar: london)
        }
        let s = current([d1: new], schedule(d1, d2))
        XCTAssertEqual(s?.days.map(\.date), [d1, d2])
        XCTAssertEqual(s?.days.first?.blocks.map(\.title), ["New"])
        XCTAssertNil(current([d2: new], nil), "without today there is nothing to show")
    }

    func testFollowsTheTimeZone() throws {
        var mumbai = london
        mumbai.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        let now = DateKey.instant(d1, minutes: 7 * 60, calendar: mumbai)
        XCTAssertEqual(schedule(d1).moments(from: now, calendar: mumbai).first?.now?.title, "Gym")
    }

    func testClocksGoingBackDoesNotShiftTheDay() throws {
        XCTAssertEqual(try moment("2026-10-25", "06:30", in: schedule("2026-10-25")).now?.title, "Gym")
    }

    func testTheRealScheduleHasAlwaysSomethingToShow() throws {
        let s = WidgetSchedule(days: [.init(date: Fixtures.scheduleDate, blocks: try fixtureBlocks())], calendar: london)
        for m in s.moments(from: at(Fixtures.scheduleDate, "00:00"), calendar: london).dropLast() {
            XCTAssertTrue(m.now != nil || m.next != nil, "\(m.date)")
        }
    }

    // MARK: sharing with the widget

    func testReadsWhatTheSigningProfileAllows() {
        func profile(_ entitlements: String) -> Data {
            Data([0x30, 0x82, 0xFF, 0x00]) + Data("""
            <?xml version="1.0" encoding="UTF-8"?>
            <plist version="1.0"><dict><key>Name</key><string>XTL profile</string><key>Entitlements</key><dict>\(entitlements)</dict></dict></plist>
            """.utf8) + Data([0xA0, 0x82, 0xFE])
        }
        let group = "<key>com.apple.security.application-groups</key><array><string>group.XTL-9.com.puneet.tracker</string></array>"
        XCTAssertEqual(SigningProfile(profile(group)).appGroups, ["group.XTL-9.com.puneet.tracker"])
        XCTAssertNil(SigningProfile(profile(group)).sharedKeychainGroup)
        XCTAssertEqual(SigningProfile(Data([1, 2, 3])).appGroups, [])

        func keychain(_ name: String) -> String? {
            SigningProfile(profile("<key>keychain-access-groups</key><array><string>\(name)</string></array>")).sharedKeychainGroup
        }
        XCTAssertEqual(keychain("AB12CD34EF.*"), "AB12CD34EF.tracker.widget")
        XCTAssertNil(keychain("AB12CD34EF.com.puneet.tracker"), "the app's own group is not one the widget can open")
    }

    func testStoreReportsOnlyRealChangesAndForgetsOnSignOut() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = WidgetStore(FolderStorage(folder: folder))
        XCTAssertNil(store.read())
        XCTAssertTrue(store.write(schedule(d1)))
        XCTAssertFalse(store.write(schedule(d1)), "unchanged: no reload")
        XCTAssertTrue(store.write(schedule(d1, d2)))
        XCTAssertEqual(store.read(), schedule(d1, d2))
        XCTAssertFalse(store.hasDrawn)
        store.markDrawn()
        XCTAssertTrue(store.hasDrawn)
        store.clear()
        XCTAssertNil(store.read())
        XCTAssertFalse(store.hasDrawn)
    }
}
