import XCTest
@testable import TrackerCore

final class SleepPlanTests: XCTestCase {
    let today = "2026-12-22"
    var settings: SleepSettings = { var s = SleepSettings(); s.alarm = true; return s }()

    func day(_ offset: Int) -> String { DateKey.adding(days: offset, to: today, calendar: london) }

    func plan(_ date: String, first: String?, bed: String = "11:30 PM–6:30 AM") -> DayPlan {
        var sleep = block(9, "24:00", "Sleep"); sleep.label = bed
        let blocks = [block(1, "00:00", "Sleep", bookend: true), sleep] + (first.map { [block(2, $0, "First")] } ?? [])
        return DayPlan(date: date, blocks: blocks, calendar: london)
    }

    func changes(_ plans: [DayPlan], existing: [ScheduledAlarm] = [], now: String = "05:00") -> WakeAlarmChanges {
        WakeAlarmPlanner.changes(existing: existing, plans: plans, today: today, now: at(today, now), settings: settings, calendar: london)
    }

    func alarm(_ day: String, _ time: String) -> ScheduledAlarm { ScheduledAlarm(id: UUID(), fire: at(day, time)) }

    // MARK: wake-up time and bedtime

    func testWakesForTheFirstBlockNotTheSleepBookend() throws {
        XCTAssertEqual(SleepPlan.wake(try fixturePlan(), settings: settings), at(today, "06:30"))
        settings.alarmLead = 15
        XCTAssertEqual(SleepPlan.wake(try fixturePlan(), settings: settings), at(today, "06:15"))
    }

    func testNoWakeUpWhenNothingStartsBeforeNoon() {
        XCTAssertNil(SleepPlan.wake(plan(today, first: nil), settings: settings))
        XCTAssertNil(SleepPlan.wake(plan(today, first: "12:00"), settings: settings))
        XCTAssertNotNil(SleepPlan.wake(plan(today, first: "11:59"), settings: settings))
    }

    func testLeadNeverMovesTheAlarmToTheDayBefore() {
        settings.alarmLead = 60
        XCTAssertEqual(SleepPlan.wake(plan(today, first: "0:30"), settings: settings), at(today, "00:00"))
    }

    func testBedtimeIsTheScheduledOneUnlessTheNextDayStartsEarly() throws {
        let p = try fixturePlan()
        XCTAssertEqual(SleepPlan.bedtime(p, wake: nil, settings: settings), at(today, "23:30"))
        XCTAssertEqual(SleepPlan.bedtime(p, wake: at(day(1), "09:00"), settings: settings), at(today, "23:30"))
        XCTAssertEqual(SleepPlan.bedtime(p, wake: at(day(1), "05:00"), settings: settings), at(today, "22:00"))
        settings.goalMinutes = 8 * 60
        XCTAssertEqual(SleepPlan.bedtime(p, wake: at(day(1), "06:30"), settings: settings), at(today, "22:30"))
    }

    func testABedtimeTheUserChoseIsNotBroughtForward() {
        var sleep = block(9, "24:00", "Sleep"); sleep.label = "12:00–6:30 AM"   // how the server writes midnight
        sleep.tags = [Tag(t: "bedtime", tx: "BEDTIME SET BY YOU")]
        let p = DayPlan(date: today, blocks: [sleep], calendar: london)
        XCTAssertEqual(SleepPlan.bedtime(p, wake: at(day(1), "05:00"), settings: settings), at(today, "24:00"))
    }

    func testBedtimeWithoutAUsableLabelIsMidnight() {
        XCTAssertEqual(SleepPlan.bedtime(plan(today, first: "7:00", bed: ""), wake: nil, settings: settings), at(today, "24:00"))
        XCTAssertNil(SleepPlan.bedtime(DayPlan(date: today, blocks: [block(1, "9:00", "Work")], calendar: london), wake: nil, settings: settings))
    }

    // MARK: alarms

    func testAddsAWeekOfAlarmsUsingTheUsualTimeForUnknownDays() {
        let c = changes([plan(today, first: "6:30"), plan(day(1), first: "6:30"), plan(day(2), first: "3:00")])
        XCTAssertEqual(c.add, [at(today, "06:30"), at(day(1), "06:30"), at(day(2), "03:00")] + (3...7).map { at(day($0), "06:30") })
        XCTAssertTrue(c.cancel.isEmpty)
    }

    func testPlanningAgainChangesNothing() {
        let plans = [plan(today, first: "6:30"), plan(day(1), first: "7:00")]
        let held = changes(plans).add.map { ScheduledAlarm(id: UUID(), fire: $0) }
        XCTAssertEqual(changes(plans, existing: held), WakeAlarmChanges())
    }

    func testMovingTheFirstBlockMovesOnlyThatAlarm() {
        let before = (0...2).map { plan(day($0), first: "6:30") }
        let held = changes(before).add.map { ScheduledAlarm(id: UUID(), fire: $0) }
        let c = changes([before[0], plan(day(1), first: "8:00"), before[2]], existing: held)
        XCTAssertEqual(c, WakeAlarmChanges(add: [at(day(1), "08:00")], cancel: [held[1].id]))
    }

    func testKeepsEveryAlarmWhenNothingCouldBeLoaded() {
        let held = (0...7).map { alarm(day($0), "06:30") }
        XCTAssertEqual(changes([], existing: held), WakeAlarmChanges())
        XCTAssertEqual(changes([]), WakeAlarmChanges())
    }

    func testAMissingNearbyDayKeepsItsOwnAlarm() {
        let held = alarm(day(1), "05:00")
        let c = changes([plan(today, first: "6:30"), plan(day(2), first: "6:30")], existing: [held])
        XCTAssertTrue(c.cancel.isEmpty)
        XCTAssertFalse(c.add.contains(at(day(1), "06:30")))
    }

    func testClearedMorningCancelsAndDuplicatesAreRemoved() {
        let a = alarm(today, "06:30"), b = alarm(day(1), "06:30"), twin = alarm(day(1), "06:30")
        let c = changes([plan(today, first: nil), plan(day(1), first: "6:30"), plan(day(2), first: "6:30")], existing: [a, b, twin])
        XCTAssertEqual(c.cancel, [a.id, twin.id])
    }

    func testARingingAlarmIsLeftAloneAndNotSetAgain() {
        let c = changes([plan(today, first: "6:30")], existing: [alarm(today, "06:30")], now: "06:31")
        XCTAssertTrue(c.cancel.isEmpty)
        XCTAssertFalse(c.add.contains(at(today, "06:30")))
    }

    func testTurningTheAlarmOffCancelsThemAll() {
        settings.alarm = false
        let held = [alarm(today, "06:30"), alarm(day(4), "06:30")]
        XCTAssertEqual(changes([plan(today, first: "6:30")], existing: held), WakeAlarmChanges(cancel: held.map(\.id)))
    }

    func testAlarmsFollowTheWallClockWhenTheClocksChange() {
        let p = plan("2027-03-27", first: "6:30")   // UK clocks go forward on the 28th
        let c = WakeAlarmPlanner.changes(existing: [], plans: [p], today: "2027-03-27", now: at("2027-03-27", "05:00"), settings: settings, calendar: london)
        XCTAssertEqual(c.add[1], at("2027-03-28", "06:30"))
    }

    // MARK: wind-down reminder

    func notifications(_ plans: [DayPlan], enabled: Bool = true) -> [PlannedNotification] {
        var n = NotificationSettings(); n.enabled = enabled
        return NotificationPlanner.plan(days: plans.map { NotificationDay(plan: $0, checks: [:]) }, now: at(today, "05:00"), settings: n, sleep: settings)
    }

    func testWindDownReminderReplacesTheSleepBlockOne() throws {
        let n = notifications([plan(today, first: "6:30"), plan(day(1), first: "5:30")])
        XCTAssertFalse(n.contains { $0.title.contains("Sleep") })
        let bed = try XCTUnwrap(n.first { $0.id == "bed|\(today)" })
        XCTAssertEqual(bed.fire, at(today, "22:00"))
        XCTAssertEqual(bed.title, "🌙 Bed by 10:30 PM")
        XCTAssertEqual(bed.body, "Time to wind down. Up at 5:30 AM.")
    }

    func testOneBedtimeReminderWhileTheWidgetShowsTheBlocks() {
        let days = [NotificationDay(plan: plan(today, first: "6:30"), checks: [:])]
        func kinds(_ sleep: SleepSettings) -> [PlannedNotification.Kind] {
            NotificationPlanner.plan(days: days, now: at(today, "05:00"), settings: NotificationSettings(), widgetShowsBlocks: true, sleep: sleep).map(\.kind)
        }
        XCTAssertEqual(kinds(settings), [.dayReview, .bedtime])
        settings.windDown = false
        XCTAssertEqual(kinds(settings), [.dayReview, .blockStart])
    }

    func testReminderForABedtimeAfterMidnightSurvivesMidnight() throws {
        var sleep = block(9, "24:00", "Sleep"); sleep.label = "1:00–9:00 AM"
        sleep.tags = [Tag(t: "bedtime", tx: "BEDTIME SET BY YOU")]
        let days = [DayPlan(date: today, blocks: [sleep], calendar: london), plan(day(1), first: "9:00")].map { NotificationDay(plan: $0, checks: [:]) }
        let n = NotificationPlanner.plan(days: days, now: at(day(1), "00:10"), settings: NotificationSettings(), sleep: settings)
        let bed = try XCTUnwrap(n.first)
        XCTAssertEqual(bed.id, "bed|\(today)")
        XCTAssertEqual(bed.fire, at(day(1), "00:30"))
        XCTAssertEqual(bed.title, "🌙 Bed by 1:00 AM")
        XCTAssertEqual(bed.body, "Time to wind down. Up at 9:00 AM.")
    }

    func testWindDownOffBringsBackTheSleepBlockReminder() {
        settings.windDown = false
        let n = notifications([plan(today, first: "6:30")])
        XCTAssertFalse(n.contains { $0.kind == .bedtime })
        XCTAssertTrue(n.contains { $0.title.contains("Sleep") })
    }

    func testNoWindDownReminderWithNotificationsOff() {
        XCTAssertTrue(notifications([plan(today, first: "6:30")], enabled: false).isEmpty)
    }

    func testBedtimeReminderOfADayThatCouldNotBeLoadedStays() {
        let id = PlannedNotification.bedtimeID(today)
        XCTAssertEqual(BackgroundRefresh.obsolete(pending: [id], planned: [], unloadedDays: [today]), [])
        XCTAssertEqual(BackgroundRefresh.obsolete(pending: [id], planned: []), [id])
    }
}
