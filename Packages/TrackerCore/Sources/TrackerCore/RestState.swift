import Foundation

/// A rest between two gym sets. It is the only thing the app shows as a Live Activity; schedule blocks are
/// ordinary notifications (`NotificationPlanner`). Plain data so it can be tested anywhere.
public struct RestState: Codable, Hashable, Sendable {
    public var label: String           // the exercise being rested from
    public var start: Date
    public var end: Date

    public init(label: String, start: Date, seconds: Int) {
        self.label = label; self.start = start
        end = start.addingTimeInterval(Double(max(seconds, 1)))
    }

    /// Whether the rest has finished at [now]. The widget asks this when it draws, because the app is usually
    /// suspended when a rest ends and can't take the activity down until it runs again.
    public func isOver(at now: Date) -> Bool { now >= end }
}

#if canImport(ActivityKit)
import ActivityKit

public struct TrackerActivityAttributes: ActivityAttributes {
    public typealias ContentState = RestState
    public init() {}
}
#endif
