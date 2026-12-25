import XCTest
@testable import TrackerCore

final class NotificationPlannerTests: XCTestCase {
    var plan: DayPlan!
    var d: String { plan.date }
    var settings = NotificationSettings()

    override func setUpWithError() throws { plan = try fixturePlan() }

    func make(now: String, checks: [String: CheckState] = [:], settings: NotificationSettings? = nil, plan p: DayPlan? = nil) -> [PlannedNotification] {
        NotificationPlanner.plan(days: [NotificationDay(plan: p ?? plan, checks: checks)], now: at(d, now), settings: settings ?? self.settings)
    }

    func testPlansABlockStartHeadsUpForEachBlockWithSomethingToDo() {
        let n = make(now: "06:00")
        let blocks = n.filter { $0.kind == .blockStart }
        XCTAssertEqual(blocks.count, 12)                                   // 12 scheduled blocks, minus Wind Down (nothing to tick), plus Sleep
        XCTAssertEqual(blocks.first?.title, "🌄 Morning Routine in 5 min")
        XCTAssertEqual(blocks.first?.fire, at(d, "06:25"))
        XCTAssertEqual(blocks.map(\.fire), blocks.map(\.fire).sorted())
        XCTAssertFalse(blocks.contains { $0.title.contains("Wind Down") })
    }

    func testSleepIsNotifiedOnceAtTheEndOfTheDay() throws {
        let sleep = make(now: "00:00").filter { $0.title.contains("Sleep") }
        XCTAssertEqual(sleep.count, 1, "tonight's sleep, not the 00:00 block for last night's")
        XCTAssertEqual(sleep.first?.fire, at(d, "23:55"))
        XCTAssertEqual(sleep.first?.body, "Time for bed.")
    }

    func testTheWidgetReplacesBlockHeadsUpsButNotBedtimeOrTheCheckIn() {
        let n = NotificationPlanner.plan(days: [NotificationDay(plan: plan, checks: [:])], now: at(d, "06:00"), settings: settings, widgetShowsBlocks: true)
        XCTAssertEqual(n.map(\.kind), [.dayReview, .blockStart])
        XCTAssertEqual(n.last?.body, "Time for bed.")
    }

    func testBigBlocksNotifyEvenWithNothingLeftToTick() {
        let items = [Item(id: "a", label: "A")]
        let p = DayPlan(date: d, blocks: [block(1, "09:00", "Short", items: items, end: "10:59"), block(2, "11:00", "Work", items: items, end: "13:00"),
                                          block(3, "14:00", "Deep work", end: "18:00")], calendar: london)
        let n = make(now: "06:00", checks: ["a": CheckState(done: true)], plan: p).filter { $0.kind == .blockStart }
        XCTAssertEqual(n.map(\.blockID), ["2", "3"])
        XCTAssertTrue(n.allSatisfy { $0.pendingItems.isEmpty })
    }

    func testEndOfDayCheckInAt2130CountsTheSameAsTheApp() throws {
        let plans = try decode([String: GymPlan].self, Fixtures.gymPlans)
        let checks = try decode([String: CheckState].self, Fixtures.checks)
        let gym = try decode(GymDay.self, Fixtures.gymDay)
        let day = NotificationDay(plan: plan, checks: checks, plans: plans, gym: gym)
        let review = try XCTUnwrap(NotificationPlanner.plan(days: [day], now: at(d, "06:00"), settings: settings).first { $0.kind == .dayReview })
        XCTAssertEqual(review.fire, at(d, "21:30"))
        XCTAssertEqual(review.id, "review|\(d)")
        XCTAssertEqual(review.body, "38 of 62 done · 24 left. Tap to catch up.")   // the same 38/62 the app shows for this day
    }

    func testCheckInWithoutGymDataStillWorks() throws {
        let review = try XCTUnwrap(make(now: "06:00").first { $0.kind == .dayReview })
        XCTAssertTrue(review.body.hasPrefix("0 of 42 done"), review.body)   // ticks only
    }

    func testOnlyFutureNotificationsArePlanned() {
        let n = make(now: "12:30")
        XCTAssertTrue(n.allSatisfy { $0.fire > at(d, "12:30") })
        XCTAssertEqual(n.first?.title, "💼 Work in 5 min")
        XCTAssertEqual(n.first?.fire, at(d, "12:55"))
    }

    func testHeadsUpInThePastIsSkippedEvenIfTheBlockHasntStarted() {
        // 06:28: Morning Routine starts 06:30 but its 06:25 heads-up has gone.
        XCTAssertFalse(make(now: "06:28").contains { $0.title.contains("Morning Routine") })
    }

    func testZeroLeadFiresAtTheStartWithTheBlockTitle() {
        settings.leadMinutes = 0
        let first = make(now: "06:00").first!
        XCTAssertEqual(first.fire, at(d, "06:30"))
        XCTAssertEqual(first.title, "🌄 Morning Routine")
    }

    func testBlocksWithEverythingTickedAreSkipped() throws {
        let lunch = try XCTUnwrap(plan.blocks.first { $0.title == "Lunch" })
        let all = Dictionary(uniqueKeysWithValues: lunch.actionableItems.map { ($0.id, CheckState(done: true)) })
        XCTAssertFalse(make(now: "06:00", checks: all).contains { $0.title.contains("Lunch") })
        XCTAssertTrue(make(now: "06:00").contains { $0.title.contains("Lunch") })
    }

    func testPendingItemsExcludeTickedOnes() throws {
        let lunch = try XCTUnwrap(plan.blocks.first { $0.title == "Lunch" })
        let first = try XCTUnwrap(lunch.actionableItems.first)
        let n = try XCTUnwrap(make(now: "06:00", checks: [first.id: CheckState(done: true)]).first { $0.title.contains("Lunch") })
        XCTAssertFalse(n.pendingItems.contains(first))
        XCTAssertEqual(n.pendingItems.count, lunch.actionableItems.count - 1)
    }

    func testBodyListsThreeItemsThenCountsTheRestAndWater() {
        let items = (1...5).map { Item(id: "i\($0)", label: "Task \($0)") } + [Item(id: "w1", label: "w", type: "water", macro: "300ml"), Item(id: "w2", label: "w", type: "water", macro: "300ml")]
        var b = block(1, "09:00", "Big", items: items); b.label = "9:00–10:00 AM"
        let body = NotificationPlanner.body(for: b, pending: items)
        XCTAssertEqual(body, "9:00–10:00 AM\n• Task 1\n• Task 2\n• Task 3\n+2 more · 💧 600ml")
    }

    func testGymBlocksAlwaysNotifyAndPointToTheApp() {
        let p = DayPlan(date: d, blocks: [block(1, "07:00", "Gym", gym: true), block(2, "00:00", "Sleep", bookend: true)], calendar: london)
        let n = make(now: "06:00", plan: p).filter { $0.kind == .blockStart }
        XCTAssertEqual(n.count, 1)
        XCTAssertTrue(n[0].body.contains("Log your sets in the app"))
    }

    func testEmptyBlocksOnlyWhenAsked() {
        settings.includeEmptyBlocks = true
        XCTAssertTrue(make(now: "06:00").contains { $0.title.contains("Wind Down") })
    }

    func testDisabledAndPartiallyDisabled() {
        settings.enabled = false
        XCTAssertTrue(make(now: "06:00").isEmpty)
        settings = NotificationSettings(); settings.blockStarts = false
        XCTAssertEqual(make(now: "06:00").map(\.kind), [.dayReview])
        settings = NotificationSettings(); settings.endOfDay = false
        XCTAssertFalse(make(now: "06:00").contains { $0.kind == .dayReview })
    }

    func testCappedAtMaxPendingKeepingTheEarliest() {
        settings.maxPending = 3
        let n = make(now: "06:00")
        XCTAssertEqual(n.count, 3)
        XCTAssertEqual(n.map(\.fire), make(now: "06:00", settings: NotificationSettings()).prefix(3).map(\.fire))
    }

    func testSeveralDaysAreMergedInTimeOrder() throws {
        let tomorrow = DayPlan(date: "2026-12-23", blocks: try fixtureBlocks(), calendar: london)
        let days = [NotificationDay(plan: tomorrow, checks: [:]), NotificationDay(plan: plan, checks: [:])]
        let n = NotificationPlanner.plan(days: days, now: at(d, "20:00"), settings: settings)
        XCTAssertEqual(n.map(\.fire), n.map(\.fire).sorted())
        XCTAssertTrue(n.contains { $0.date == "2026-12-23" })
        XCTAssertTrue(n.contains { $0.date == d })
    }

    func testUsesLocalWallClockOnTheDayClocksChange() {
        let day = "2027-03-28"   // UK clocks go forward
        let p = DayPlan(date: day, blocks: [block(1, "07:00", "Run", items: [Item(id: "r", label: "Run")])], calendar: london)
        var s = NotificationSettings(); s.leadMinutes = 0
        let n = NotificationPlanner.plan(days: [NotificationDay(plan: p, checks: [:])], now: at(day, "00:30"), settings: s)
        XCTAssertEqual(london.component(.hour, from: n[0].fire), 7)
    }
}
