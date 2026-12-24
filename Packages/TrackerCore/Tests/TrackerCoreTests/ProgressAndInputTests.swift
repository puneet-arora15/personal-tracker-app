import XCTest
@testable import TrackerCore

final class ProgressAndInputTests: XCTestCase {
    // MARK: progress

    /// 38 / 62 and 2000 of 3400 ml, worked out independently from the same server responses.
    func testRealDayProgress() throws {
        let plans = try decode([String: GymPlan].self, Fixtures.gymPlans)
        let checks = try decode([String: CheckState].self, Fixtures.checks)
        let gym = try decode(GymDay.self, Fixtures.gymDay)
        let p = dayProgress(blocks: try fixtureBlocks(), plans: plans, checks: checks, gym: gym)
        XCTAssertEqual(p.done, 38)
        XCTAssertEqual(p.total, 62)
        XCTAssertEqual(p.waterMl, 2000)
        XCTAssertEqual(p.waterTargetMl, 3400)
        XCTAssertEqual(p.percent, 61)
    }

    func testNonReadonlyItemsCountAndBookendsDont() {
        let a = Item(id: "a", label: "a"), b = Item(id: "b", label: "b"), ro = Item(id: "ro", label: "ro", readonly: true)
        let blocks = [block(1, "07:00", "X", items: [a, b, ro]), block(2, "00:00", "Sleep", items: [Item(id: "z", label: "z")], bookend: true)]
        let p = dayProgress(blocks: blocks, plans: [:], checks: ["a": CheckState(done: true)], gym: GymDay())
        XCTAssertEqual([p.done, p.total, p.percent], [1, 2, 50])
    }

    func testWaterCountsEvenWhenReadonlyAndSumsTickedMl() {
        let w1 = Item(id: "w1", label: "w", type: "water", macro: "500ml", readonly: true), w2 = Item(id: "w2", label: "w", type: "water", macro: "300ml")
        let p = dayProgress(blocks: [block(1, "08:00", "X", items: [w1, w2])], plans: [:], checks: ["w1": CheckState(done: true)], gym: GymDay())
        XCTAssertEqual([p.done, p.total, p.waterMl, p.waterTargetMl], [1, 2, 500, 800])
    }

    func testGymBlockCountsSetsCardioAndOnlyItsWater() throws {
        let plan = try decode(GymPlan.self, #"{"title":"t","note":"n","exercises":[{"id":"cp","name":"C","sets":2,"reps":10,"weight":32,"unit":"kg"},{"id":"te","name":"T","sets":1,"reps":10,"weight":38.75,"unit":"kg"}],"cardio":{"id":"cardio","name":"Rowing","target":"1500m","unit":"m","defaultVal":1500},"cardio2":null}"#)
        let gymBlock = block(1, "07:20", "Gym", items: [Item(id: "t1", label: "task"), Item(id: "gw", label: "w", type: "water", macro: "250ml")], gym: true)
        let gym = GymDay(sets: ["cp_0": SetData(reps: 10, weight: 32, done: true), "cp_1": SetData(reps: 10, weight: 32)], cardio: ["cardio": CardioData(actual: 1500, done: true)])
        let p = dayProgress(blocks: [gymBlock], plans: ["Upper Push": plan], checks: ["t1": CheckState(done: true), "gw": CheckState(done: true)], gym: gym)
        XCTAssertEqual([p.done, p.total, p.waterMl], [3, 5, 250])   // 3 sets + rowing + water; the plain task isn't counted
    }

    func testUnknownGymPlanContributesNothing() {
        let p = dayProgress(blocks: [block(1, "07:20", "Gym", gym: true)], plans: [:], checks: [:], gym: GymDay())
        XCTAssertEqual([p.total, p.percent], [0, 0])
    }

    // MARK: typed input

    func testRepsCapAtTwoDigitsAndDropNonDigits() {
        XCTAssertEqual(InputRules.reps("1234"), "12")
        XCTAssertEqual(InputRules.reps("1a-.5"), "15")
        XCTAssertEqual(InputRules.reps(""), "")
    }

    func testWeightKeepsTwoDigitsAndTwoDecimals() {
        for ok in ["31.5", "38.75", "46.24", "50", "0", "7.", ".5"] { XCTAssertEqual(InputRules.weight(ok), ok) }
        XCTAssertEqual(InputRules.weight("38.756"), "38.75")
        XCTAssertEqual(InputRules.weight("1234"), "12")
        XCTAssertEqual(InputRules.weight("123.456"), "12.45")
        XCTAssertEqual(InputRules.weight("31,5"), "31.5")
        XCTAssertEqual(InputRules.weight("12.3.4"), "12.34")
        XCTAssertEqual(InputRules.weight(" 31,5kg "), "31.5")
        XCTAssertEqual(InputRules.weight("-a1b"), "1")
    }

    func testDistanceAndBodyWeight() {
        XCTAssertEqual(InputRules.distance("1234567"), "12345")
        XCTAssertEqual(InputRules.bodyWeight("80.45"), "80.4")
        XCTAssertEqual(InputRules.bodyWeight("1234"), "123")
    }

    func testNumberFormatting() {
        XCTAssertEqual(InputRules.format(32), "32")
        XCTAssertEqual(InputRules.format(31.5), "31.5")
        XCTAssertEqual(InputRules.format(38.75), "38.75")
        XCTAssertEqual(InputRules.format(46.24), "46.24")
        XCTAssertEqual(InputRules.format(0), "0")
        XCTAssertEqual(InputRules.format(1500), "1500")
    }

    func testEmptyOrZeroFallsBackToThePlan() {
        XCTAssertEqual(InputRules.repsValue("", plan: 10), 10)
        XCTAssertEqual(InputRules.repsValue("0", plan: 10), 10)
        XCTAssertEqual(InputRules.repsValue("12", plan: 10), 12)
        XCTAssertEqual(InputRules.weightValue("", plan: 32), 32)
        XCTAssertEqual(InputRules.weightValue("38.75", plan: 32), 38.75)
    }

    func testBodyWeightValidation() {
        XCTAssertEqual(InputRules.bodyWeightValue("80.44"), 80.4)
        XCTAssertNil(InputRules.bodyWeightValue("999"))
        XCTAssertNil(InputRules.bodyWeightValue("0"))
        XCTAssertNil(InputRules.bodyWeightValue(""))
    }
}
