import Foundation

public struct DayProgress: Equatable, Sendable {
    public var done: Int
    public var total: Int
    public var waterMl: Int
    public var waterTargetMl: Int
    public init(done: Int = 0, total: Int = 0, waterMl: Int = 0, waterTargetMl: Int = 0) {
        self.done = done; self.total = total; self.waterMl = waterMl; self.waterTargetMl = waterTargetMl
    }
    public var percent: Int { total > 0 ? Int((Double(done) / Double(total) * 100).rounded()) : 0 }
    public var fraction: Double { total > 0 ? Double(done) / Double(total) : 0 }
}

/// Counts a day's ticks, gym sets and cardio. Same rules as the web app:
/// gym blocks count their sets/cardio (plus water items); other blocks count every non-read-only item.
public func dayProgress(blocks: [Block], plans: [String: GymPlan], checks: [String: CheckState], gym: GymDay) -> DayProgress {
    var p = DayProgress()

    func water(_ it: Item) {
        p.total += 1
        p.waterTargetMl += it.waterMl
        if checks[it.id]?.done == true { p.done += 1; p.waterMl += it.waterMl }
    }

    for b in blocks where !b.isBookend {
        if b.isGym {
            if let plan = plans[b.gymKey] {
                for ex in plan.exercises {
                    for si in 0..<ex.sets {
                        p.total += 1
                        if gym.sets[GymDay.key(ex.id, si)]?.done == true { p.done += 1 }
                    }
                }
                for c in plan.allCardio {
                    p.total += 1
                    if gym.cardio[c.id]?.done == true { p.done += 1 }
                }
            }
            for it in b.items where it.isWater { water(it) }
        } else {
            for it in b.items {
                if it.isWater { water(it) }
                else if !it.isReadonly {
                    p.total += 1
                    if checks[it.id]?.done == true { p.done += 1 }
                }
            }
        }
    }
    return p
}

/// Per-block completion, for the timeline checkmarks.
public func blockCompletion(_ block: Block, plans: [String: GymPlan], checks: [String: CheckState], gym: GymDay) -> (done: Int, total: Int) {
    let p = dayProgress(blocks: [block], plans: plans, checks: checks, gym: gym)
    return (p.done, p.total)
}
