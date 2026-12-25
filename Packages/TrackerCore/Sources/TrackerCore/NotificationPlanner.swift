import Foundation

public struct NotificationSettings: Codable, Equatable, Sendable {
    public var enabled = true
    public var leadMinutes = 5                 // heads-up before each block; 0 = at the start
    public var blockStarts = true
    public var includeEmptyBlocks = false      // short blocks with nothing to tick (e.g. Wind Down)
    public var endOfDay = true
    public var endOfDayMinutes = 21 * 60 + 30  // 9:30 PM
    public var maxPending = 60                 // iOS keeps at most 64 pending local notifications

    public init() {}
}

public struct PlannedNotification: Hashable, Identifiable, Sendable {
    public enum Kind: String, Sendable { case blockStart = "block-start", dayReview = "day-review" }
    public var id: String
    public var kind: Kind
    public var fire: Date
    public var title: String
    public var body: String
    public var date: String          // the schedule day
    public var dow: Int
    public var blockID: String?
    /// Items still unticked when this was planned, so a "Done" action can tick them without a round trip.
    public var pendingItems: [Item]

    static func blockID(_ day: String, _ block: String) -> String { "blk|\(day)|\(block)" }
    static func reviewID(_ day: String) -> String { "review|\(day)" }

    /// The schedule day in an id made by the planner; nil for any other id.
    static func day(ofID id: String) -> String? {
        let parts = id.split(separator: "|")
        guard parts.count >= 2, parts[0] == "blk" || parts[0] == "review" else { return nil }
        return String(parts[1])
    }
}

public struct NotificationDay: Sendable {
    public var plan: DayPlan
    public var checks: [String: CheckState]
    /// Optional: with the gym plans and the day's gym log, the check-in counts sets like the app does.
    public var plans: [String: GymPlan]
    public var gym: GymDay
    public init(plan: DayPlan, checks: [String: CheckState], plans: [String: GymPlan] = [:], gym: GymDay = GymDay()) {
        self.plan = plan; self.checks = checks; self.plans = plans; self.gym = gym
    }
}

/// Works out which local notifications to schedule. Local notifications need no push server (or paid
/// account), but their text is fixed when scheduled, so the app re-plans whenever ticks or the plan change.
public enum NotificationPlanner {
    /// [widgetShowsBlocks]: the Lock Screen widget has taken over from the block heads-ups. Bedtime still notifies.
    public static func plan(days: [NotificationDay], now: Date, settings: NotificationSettings, widgetShowsBlocks: Bool = false) -> [PlannedNotification] {
        guard settings.enabled else { return [] }
        var out: [PlannedNotification] = []

        for day in days {
            let plan = day.plan
            let dow = DateKey.dow(plan.date, calendar: plan.calendar)

            if settings.blockStarts {
                for seg in plan.segments where seg.block.isScheduled || seg.block.isMidnightClose {
                    // Tonight's sleep and the big blocks always notify. (Last night's sleep, at 00:00, never does.)
                    let b = seg.block
                    if widgetShowsBlocks && !b.isMidnightClose { continue }
                    let always = b.isMidnightClose || seg.isBig
                    let pending = b.actionableItems.filter { day.checks[$0.id]?.done != true }
                    let hasWork = !pending.isEmpty || b.isGym
                    if !always && !hasWork && !(settings.includeEmptyBlocks && b.items.isEmpty) { continue }

                    let fire = seg.start.addingTimeInterval(-Double(settings.leadMinutes) * 60)
                    guard fire > now else { continue }
                    out.append(PlannedNotification(
                        id: PlannedNotification.blockID(plan.date, b.id), kind: .blockStart, fire: fire,
                        title: settings.leadMinutes > 0 ? "\(b.displayTitle) in \(settings.leadMinutes) min" : b.displayTitle,
                        body: b.isMidnightClose ? "Time for bed." : body(for: b, pending: pending), date: plan.date, dow: dow, blockID: b.id, pendingItems: pending))
                }
            }

            if settings.endOfDay,
               case let fire = DateKey.instant(plan.date, minutes: settings.endOfDayMinutes, calendar: plan.calendar), fire > now {
                let p = dayProgress(blocks: plan.blocks, plans: day.plans, checks: day.checks, gym: day.gym)
                let left = p.total - p.done
                out.append(PlannedNotification(
                    id: PlannedNotification.reviewID(plan.date), kind: .dayReview, fire: fire, title: "Day check-in",
                    body: left > 0 ? "\(p.done) of \(p.total) done · \(left) left. Tap to catch up." : "Everything ticked off. Nice.",
                    date: plan.date, dow: dow, blockID: nil, pendingItems: []))
            }
        }
        return Array(out.sorted { $0.fire < $1.fire }.prefix(settings.maxPending))
    }

    static func body(for b: Block, pending: [Item]) -> String {
        var lines: [String] = [b.label]
        let shown = pending.filter { !$0.isWater }.prefix(3)
        lines += shown.map { "• \($0.label)" }
        var tail: [String] = []
        let more = pending.filter { !$0.isWater }.count - shown.count
        if more > 0 { tail.append("+\(more) more") }
        let water = pending.filter(\.isWater).reduce(0) { $0 + $1.waterMl }
        if water > 0 { tail.append("💧 \(water)ml") }
        if !tail.isEmpty { lines.append(tail.joined(separator: " · ")) }
        if b.isGym && shown.isEmpty { lines.append("Log your sets in the app") }
        return lines.joined(separator: "\n")
    }
}
