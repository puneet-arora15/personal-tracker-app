import XCTest
@testable import TrackerCore

/// Runs the real client against a real tracker server. Skipped unless TRACKER_URL and TRACKER_KEY are set:
///     scripts/contract-test.sh        (boots the backend on a temporary database for you)
final class ContractTests: XCTestCase {
    var api: TrackerAPI!
    let day = "2027-06-15"     // a Tuesday, far from any real data

    override func setUpWithError() throws {
        let env = ProcessInfo.processInfo.environment
        guard let url = env["TRACKER_URL"], let key = env["TRACKER_KEY"] else { throw XCTSkip("set TRACKER_URL and TRACKER_KEY (scripts/contract-test.sh)") }
        api = try XCTUnwrap(TrackerAPI(baseURL: url, apiKey: key))
    }

    func serverDay() async throws -> [Block] { try await api.schedule(date: day) }

    func assertConsistent(_ blocks: [Block], file: StaticString = #filePath, line: UInt = #line) {
        let times = blocks.map { $0.start.minutes }
        XCTAssertEqual(times, times.sorted(), "server order must match time order", file: file, line: line)
        for b in blocks where b.isScheduled {
            let parsed = TimeOfDay.parseLabel(b.label)
            XCTAssertNotNil(parsed, "unparseable label for \(b.title): \(b.label)", file: file, line: line)
            XCTAssertEqual(parsed?.start, b.start, b.title, file: file, line: line)
        }
    }

    func testRealScheduleDecodesAndEveryLabelParses() async throws {
        let blocks = try await serverDay()
        XCTAssertGreaterThan(blocks.count, 8)
        assertConsistent(blocks)
        // Our end-of-block rule gives exactly the end the server printed in each label.
        let sorted = ScheduleMath.sorted(blocks)
        for (b, end) in zip(sorted, ScheduleMath.endMinutes(sorted)) where b.isScheduled {
            XCTAssertEqual(TimeOfDay.parseLabel(b.label)?.end.minutes, end, b.title)
        }
    }

    func testGymPlansAndCapabilities() async throws {
        let plans = try await api.gymPlans()
        XCTAssertFalse(plans.isEmpty)
        let capabilities = try await api.capabilities()
        XCTAssertTrue(capabilities.has("plan-apply"))
    }

    func testHealthDataRoundTrip() async throws {
        let capabilities = try await api.capabilities()
        XCTAssertTrue(capabilities.has(HealthSync.capability))
        let today = DateKey.string(from: Date())
        let wake = DateKey.instant(today, minutes: 6 * 60 + 40)
        let night = SleepNight.byDay([SleepSegment(start: wake.addingTimeInterval(-7 * 3600), end: wake, stage: .core, source: "watch")])
        _ = try await HealthSync.run(lastSynced: today, today: today, api: api) { keys in
            var day = HealthDay(date: today)
            day.steps = 4321.7
            day.restingHR = 57.5
            if let n = night[today] { day.setSleep(n) }
            return .init(days: keys.dropLast().map { HealthDay(date: $0) } + [day],
                         workouts: [HealthWorkout(id: "contract", name: "Strength training", start: wake.addingTimeInterval(3600), duration: 3000, avgHR: 118.6)])
        }
        let stats = try await api.health(days: 14)
        XCTAssertEqual(stats.sleep.avgAsleepMin, 420)
        XCTAssertEqual(stats.sleep.avgWake, "06:40")
        XCTAssertEqual(stats.heart.restingHR, 57.5)
        XCTAssertEqual(stats.workouts.recent.first?.avgHR, 119)
        try await api.deleteHealth()
        let erased = try await api.health(days: 14)
        XCTAssertTrue(erased.isEmpty)
    }

    func testEditingADayThroughTheRealServer() async throws {
        func apply(_ op: PlanOp) async throws -> [OpResult] { try await api.planApply(PlanApplyRequest(ops: [op])).results }
        _ = try await apply(PlanOp(.regenerateDay, date: day))

        // 1. a call inside the afternoon work block
        var r = try await apply(PlanOp(.addBlock, date: day, time: "15:00", endTime: "15:30", title: "Call plumber", emoji: "📞"))
        XCTAssertTrue(r[0].ok, r[0].error ?? "")
        var blocks = try await serverDay()
        assertConsistent(blocks)
        XCTAssertEqual(blocks.first { $0.title == "Call plumber" }?.label, "3:00–3:30 PM")
        XCTAssertEqual(blocks.first { $0.title == "Work (cont.)" }?.label, "3:30–6:00 PM")

        // 2. move the gym to the evening
        let gym = try XCTUnwrap(blocks.first { $0.isGym })
        r = try await apply(PlanOp(.updateBlock, date: day, blockId: gym.serverID, time: "17:00"))
        XCTAssertTrue(r[0].ok, r[0].error ?? "")
        blocks = try await serverDay()
        assertConsistent(blocks)
        XCTAssertEqual(blocks.first { $0.isGym }?.time, "17:00")
        XCTAssertEqual(blocks.last { $0.title == "Work (cont.)" }?.label, "5:45–6:00 PM", "work goes on after the gym")
        XCTAssertTrue(DayPlan(date: day, blocks: blocks, calendar: london).freeSlots.contains { $0.start.hhmm == "06:50" }, "the gym's old time")

        // 3. drop lunch, then reading the day back gives a plan the app can run
        let lunch = try XCTUnwrap(blocks.first { $0.title == "Lunch" })
        r = try await apply(PlanOp(.deleteBlock, date: day, blockId: lunch.serverID))
        XCTAssertTrue(r[0].ok, r[0].error ?? "")
        blocks = try await serverDay()
        assertConsistent(blocks)
        XCTAssertFalse(blocks.contains { $0.title == "Lunch" })
        let plan = DayPlan(date: day, blocks: blocks, calendar: london)
        XCTAssertEqual(plan.current(at: at(day, "15:10"))?.block.title, "Call plumber")

        // 4. conflicts are reported, and the day is unchanged
        let before = blocks.map(\.title)
        r = try await apply(PlanOp(.addBlock, date: day, time: "17:00", title: "Clash"))
        XCTAssertFalse(r[0].ok)
        let unchanged = try await serverDay().map(\.title)
        XCTAssertEqual(unchanged, before)

        // 5. regenerate puts the template back
        r = try await apply(PlanOp(.regenerateDay, date: day))
        XCTAssertTrue(r[0].ok, r[0].error ?? "")
        blocks = try await serverDay()
        XCTAssertFalse(blocks.contains { $0.title == "Call plumber" })
        assertConsistent(blocks)
    }

    func testTicksAndTheLog() async throws {
        let blocks = try await serverDay()
        let item = try XCTUnwrap(blocks.flatMap(\.items).first { !$0.isReadonly && !$0.isWater })
        let on = try await api.toggleCheck(date: day, dow: DateKey.dow(day), item: item)
        XCTAssertTrue(on.done)
        let checks = try await api.checks(date: day)
        XCTAssertEqual(checks[item.id]?.done, true)
        let off = try await api.toggleCheck(date: day, dow: DateKey.dow(day), item: item)
        XCTAssertFalse(off.done)
        let log = try await api.log(weekStart: DateKey.weekStart(of: day))
        XCTAssertTrue(log.contains { $0.label == item.label })
    }

    func testGymSetValidationMessageSurvivesTheRoundTrip() async throws {
        let ex = Exercise(id: "cp", name: "Chest", sets: 4, reps: 10, weight: 32, unit: "kg")
        do { _ = try await api.saveSet(date: day, dow: 1, ex: ex, setIndex: 0, reps: 1234, weight: 30); XCTFail("should be rejected") }
        catch { XCTAssertEqual(error.localizedDescription, "reps must be a whole number 0–99") }
        let pr = try await api.saveSet(date: day, dow: 1, ex: ex, setIndex: 0, reps: 12, weight: 38.75)
        XCTAssertTrue(pr)
        let (done, _) = try await api.toggleSetDone(date: day, dow: 1, ex: ex, setIndex: 0, reps: 12, weight: 38.75)
        XCTAssertTrue(done)
        let gymDay = try await api.gym(date: day)
        XCTAssertEqual(gymDay.sets["cp_0"]?.weight, 38.75)
    }

    func testTodosRoundTrip() async throws {
        let t = try await api.addTodo(title: "Contract test", due: day, priority: "high", source: "siri")
        XCTAssertEqual(t.priority, "high")
        try await api.updateTodo(id: t.id, due: "")
        try await api.updateTodo(id: t.id, done: true)
        let all = try await api.todos()
        XCTAssertEqual(all.first { $0.id == t.id }?.done, true)
        XCTAssertNil(all.first { $0.id == t.id }?.due)
        try await api.deleteTodo(id: t.id)
        let remaining = try await api.todos()
        XCTAssertFalse(remaining.contains { $0.id == t.id })
    }

    func testTodoStepsRoundTrip() async throws {
        guard try await api.capabilities().has(TodoStep.capability) else { return }   // server predates steps
        let steps = [TodoStep(title: "Open the laptop", minutes: 2), TodoStep(title: "Fill in the form")]
        let t = try await api.addTodo(title: "Contract steps", steps: steps)
        XCTAssertEqual(t.steps, steps)
        let after = t.finishingNextStep()
        try await api.updateTodo(id: t.id, steps: after.steps)
        let saved = try await api.todos().first { $0.id == t.id }
        XCTAssertEqual(saved, after)
        try await api.updateTodo(id: t.id, steps: TodoStep.cleaned(Array(repeating: TodoStep(title: String(repeating: "x", count: 200), minutes: 999), count: 20)))
        try await api.updateTodo(id: t.id, steps: [])
        let cleared = try await api.todos().first { $0.id == t.id }
        XCTAssertEqual(cleared?.steps, [])
        try await api.deleteTodo(id: t.id)
    }

    func testTodoSectionsRoundTrip() async throws {
        guard try await api.capabilities().has("todo-sections") else { return }   // server predates sections
        let home = try await api.addTodoSection(name: "Contract home"), work = try await api.addTodoSection(name: "Contract work")
        do { try await api.addTodoSection(name: "contract HOME"); XCTFail("a repeated name was accepted") }
        catch { XCTAssertEqual(error.localizedDescription, "You already have a section called “contract HOME”") }

        let t = try await api.addTodo(title: "Fix tap", sectionId: home.id)
        XCTAssertEqual(t.sectionId, home.id)
        try await api.updateTodo(id: t.id, sectionId: TodoSection.none)
        var saved = try await api.todos().first { $0.id == t.id }
        XCTAssertNil(saved?.sectionId)
        try await api.updateTodo(id: t.id, sectionId: work.id)

        try await api.renameTodoSection(id: work.id, name: "Contract office")
        let moved = try await api.todoSections().moving(work.id, by: -1)
        try await api.orderTodoSections(ids: XCTUnwrap(moved).map(\.id))
        let names = try await api.todoSections().map(\.name)
        XCTAssertEqual(names, ["Contract office", "Contract home"])

        try await api.deleteTodoSection(id: work.id)
        saved = try await api.todos().first { $0.id == t.id }
        XCTAssertNotNil(saved, "deleting a section keeps its to-dos")
        XCTAssertNil(saved?.sectionId)
        try await api.deleteTodo(id: t.id)
        try await api.deleteTodoSection(id: home.id)
    }

    func testPlanRulesRoundTrip() async throws {
        guard try await api.capabilities().has(PlanRule.capability) else { return }   // server predates rules
        let r = try await api.addPlanRule("Leave 90 minutes between a meal and the gym")
        do { try await api.addPlanRule("leave 90 minutes between a meal and the GYM"); XCTFail("a repeated rule was accepted") }
        catch { XCTAssertEqual(error.localizedDescription, "You already have that rule") }
        try await api.updatePlanRule(id: r.id, text: "Leave 2 hours")
        let applied = try await api.planApply(PlanApplyRequest(ops: [PlanOp(.addRule, text: "Getting to the gym takes 25 minutes")]))
        XCTAssertEqual(applied.failures, [])
        let all = try await api.planRules()
        XCTAssertEqual(all.map(\.text), ["Leave 2 hours", "Getting to the gym takes 25 minutes"])
        for r in all { try await api.deletePlanRule(id: r.id) }
        let left = try await api.planRules()
        XCTAssertEqual(left, [])
    }

    func testReminderIsImportedOnce() async throws {
        guard try await api.capabilities().has(ReminderImport.capability) else { return }   // server predates imports
        let r = ImportableReminder(sharedID: "contract-\(UUID().uuidString)", localID: "local", title: "From Reminders", notes: "2 litres",
                                   due: DateComponents(year: 2026, month: 12, day: 25, hour: 9, minute: 30), priority: 1)
        for _ in 1...2 {
            let out = await ReminderImport.run([r], sent: [], api: api)   // the second time, as if the first answer was lost
            XCTAssertNil(out.error)
            XCTAssertEqual(out.sent, [r.key, "local"])
        }
        let saved = try await api.todos().filter { $0.title == "From Reminders" }
        XCTAssertEqual(saved.count, 1)
        let t = try XCTUnwrap(saved.first)
        XCTAssertEqual([t.due, t.dueTime, t.priority, t.notes, t.source], ["2026-12-25", "09:30", "high", "2 litres", "reminders"])
        try await api.deleteTodo(id: t.id)
    }

    func testGroceriesAreImportedIntoTheirSection() async throws {
        guard try await api.capabilities().has(ReminderImport.capability) else { return }
        for item in ["Milk", "Eggs"] {
            let r = ImportableReminder(list: .groceries, sharedID: "contract-\(UUID().uuidString)", localID: "local", title: item)
            let out = await ReminderImport.run([r], sent: [], api: api)
            XCTAssertNil(out.error)
        }
        let made = try await api.todoSections().filter { $0.name == "Groceries" }
        XCTAssertEqual(made.count, 1)
        let section = try XCTUnwrap(made.first)
        let saved = try await api.todos().filter { $0.sectionId == section.id }
        XCTAssertEqual(Set(saved.map(\.title)), ["Milk", "Eggs"])
        for t in saved { try await api.deleteTodo(id: t.id) }
        try await api.deleteTodoSection(id: section.id)
    }

    func testWeightRoundTrip() async throws {
        try await api.saveWeight(date: day, kg: 80.4)
        let saved = try await api.weight(date: day)
        XCTAssertEqual(saved, 80.4)
        try await api.saveWeight(date: day, kg: nil)
        let cleared = try await api.weight(date: day)
        XCTAssertNil(cleared)
    }

    func testStatsAndWeekConfigDecode() async throws {
        let s = try await api.stats(days: 14)
        XCTAssertEqual(s.workouts.byWeek.count, 8)
        _ = try await api.badmintonDays(weekStart: DateKey.weekStart(of: day))
    }

    func testGymPlanEditsRoundTrip() async throws {
        guard try await api.capabilities().has("gym-ops") else { return }   // server predates gym plan edits
        let before = try await api.gymPlans()
        let r = try await api.planApply(PlanApplyRequest(ops: [PlanOp(.updateExercise, gymKey: "Upper Push", exerciseId: "cp", weight: 38.75)]))
        XCTAssertEqual(r.failures, [])
        let changed = try await api.gymPlans()
        XCTAssertEqual(changed["Upper Push"]?.exercises.first { $0.id == "cp" }?.weight, 38.75)
        let undo = try await api.planApply(PlanApplyRequest(ops: try XCTUnwrap(r.undo)))
        XCTAssertEqual(undo.failures, [])
        let after = try await api.gymPlans()
        XCTAssertEqual(after, before)
    }

    func testWeeklyChangeReachesComingDays() async throws {
        guard try await api.capabilities().has("week-ops") else { return }   // server predates weekly changes
        let all = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"], ahead = DateKey.adding(days: 9, to: DateKey.string(from: Date()))
        let r = try await api.planApply(PlanApplyRequest(ops: [PlanOp(.addWeekly, time: "15:05", endTime: "15:25", title: "Weekly walk", days: all)]))
        XCTAssertEqual(r.failures, [])
        let changed = try await api.schedule(date: ahead)
        XCTAssertTrue(changed.contains { $0.title == "Weekly walk" })
        let reset = try await api.planApply(PlanApplyRequest(ops: [PlanOp(.resetWeekly, days: all)]))
        XCTAssertEqual(reset.failures, [])
        let after = try await api.schedule(date: ahead)
        XCTAssertFalse(after.contains { $0.title == "Weekly walk" })
    }

    func testBedtimeAndWakeUpMoveTheDayAndTheAlarm() async throws {
        guard try await api.capabilities().has("sleep-ops") else { return }   // server predates bedtime changes
        let date = "2027-06-07"   // a Monday no other test uses
        let before = try await api.schedule(date: date)
        func moved(_ title: String, _ time: String, _ end: String) throws -> PlanOp.BlockTime {
            PlanOp.BlockTime(blockId: try XCTUnwrap(before.first { $0.title.hasPrefix(title) && !$0.isBookend }?.serverID), time: time, endTime: end)
        }
        let op = PlanOp(.setSleep, date: date, wakeTime: "05:30", bedtime: "22:30",
                        blocks: [try moved("Morning Routine", "05:30", "05:50"), try moved("Dinner", "19:30", "20:30"), try moved("SnapSmart", "18:00", "19:30"),
                                 try moved("Pre-Bed", "20:30", "21:30"), try moved("Wind Down", "21:30", "22:30")])
        let r = try await api.planApply(PlanApplyRequest(ops: [op]))
        XCTAssertEqual(r.failures, [])

        let plan = DayPlan(date: date, blocks: try await api.schedule(date: date), calendar: london)
        XCTAssertEqual(SleepPlan.wake(plan, settings: SleepSettings()), at(date, "05:30"))
        XCTAssertEqual(SleepPlan.bedtime(plan, wake: nil, settings: SleepSettings()), at(date, "22:30"))

        let late = try await api.planApply(PlanApplyRequest(ops: [PlanOp(.setSleep, date: date, bedtime: "01:00")]))
        XCTAssertEqual(late.failures, [])
        let latePlan = DayPlan(date: date, blocks: try await api.schedule(date: date), calendar: london)
        XCTAssertEqual(SleepPlan.bedtime(latePlan, wake: at("2027-06-08", "06:30"), settings: SleepSettings()), at("2027-06-08", "01:00"))

        let refused = try await api.planApply(PlanApplyRequest(ops: [PlanOp(.setSleep, date: date, wakeTime: "09:00")]))
        XCTAssertTrue(try XCTUnwrap(refused.failures.first?.error).contains("must start at the wake-up time"))
    }

    func testWrongKeyIsRejectedWithTheServersMessage() async throws {
        let bad = try XCTUnwrap(TrackerAPI(baseURL: api.baseURL.absoluteString, apiKey: "wrong"))
        do { _ = try await bad.todos(); XCTFail() } catch { XCTAssertEqual(error as? APIError, .server("Unauthorized", status: 401)) }
    }

    func testPlanChatAnswersOrSaysItIsNotSetUp() async throws {
        do {
            var request = PlanChatRequest(message: "hello", date: day, today: day, timezone: "UTC")
            request.photo = Data([0xFF, 0xD8, 0xFF, 0xE0]) + Data(count: 300_000)   // the size of a real photo
            let r = try await api.planChat(request)
            XCTAssertNotNil(r.reply)
        } catch APIError.server(_, status: 503) {
            // this server has no Claude login or key
        }
    }

    func testSigningInWithARealServer() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let firebase = env["FIREBASE_URL"], let url = env["TRACKER_URL"] else { throw XCTSkip("set FIREBASE_URL (scripts/contract-test.sh)") }
        let flow = try SignInFlow(server: url, firebaseBase: firebase)
        do { _ = try await flow.signIn(email: "me@example.com", password: "wrong", deviceName: "iPhone"); XCTFail("wrong password accepted") }
        catch { XCTAssertEqual(error as? SignInError, .firebase("Wrong email or password")) }

        let key = try await flow.signIn(email: "me@example.com", password: "correct horse", deviceName: "iPhone")
        let phone = try XCTUnwrap(TrackerAPI(baseURL: url, apiKey: key))
        _ = try await phone.todos()

        let siriKey = try await phone.createAutomationKey(name: "Siri")
        let siri = try XCTUnwrap(TrackerAPI(baseURL: url, apiKey: siriKey))
        try await siri.addTodo(title: "From Siri", due: nil, priority: "normal")
        do { _ = try await siri.todos(); XCTFail("an automation key can read") }
        catch { XCTAssertEqual(error as? APIError, .server("This key can only add to-dos", status: 403)) }

        let devices = try await phone.devices()
        XCTAssertEqual(devices.first(where: \.isThisPhone)?.name, "iPhone")
        let siriDevice = try XCTUnwrap(devices.first { !$0.isPhone })
        XCTAssertEqual(siriDevice.lastUsedDay.count, 10)
        try await phone.revokeDevice(id: siriDevice.id)
        do { try await siri.addTodo(title: "x", due: nil, priority: "normal"); XCTFail("a revoked key works") }
        catch { XCTAssertEqual((error as? APIError)?.isUnauthorized, true) }

        try await phone.signOut()
        do { _ = try await phone.todos(); XCTFail("a signed-out key works") }
        catch { XCTAssertEqual((error as? APIError)?.isUnauthorized, true) }
    }
}
