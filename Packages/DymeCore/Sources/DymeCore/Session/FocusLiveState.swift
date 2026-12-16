import Foundation

/// What the Live Activity (Dynamic Island and Lock Screen) shows while a focus session runs.
/// Pure data plus the few rules the island needs, so the widget stays a thin view.
/// It carries no Screen Time minutes: only the session's times and today's rating change.
public struct FocusLiveState: Codable, Hashable, Sendable {
    public var start: Date
    public var plannedEnd: Date
    /// Today's behaviour rating change so far (`BehaviorVerdict.delta`). Nil when today isn't rated yet.
    public var ratingChange: Double?

    public init(start: Date, plannedEnd: Date, ratingChange: Double? = nil) {
        self.start = start
        self.plannedEnd = max(plannedEnd, start)
        self.ratingChange = ratingChange
    }

    public init(session: FocusSessionController.Active, ratingChange: Double? = nil) {
        self.init(start: session.start,
                  plannedEnd: session.start.addingTimeInterval(max(session.plannedMinutes, 0) * 60),
                  ratingChange: ratingChange)
    }

    /// Share of the planned time done, 0...1. A zero-length plan counts as done.
    public func progress(at now: Date) -> Double {
        let total = plannedEnd.timeIntervalSince(start)
        guard total > 0 else { return 1 }
        return min(max(now.timeIntervalSince(start) / total, 0), 1)
    }

    /// The planned time is up. Ending now records a completed session.
    public func isComplete(at now: Date) -> Bool { now >= plannedEnd }

    /// "+4", "−3" or "±0", rounded to whole points. Nil when today isn't rated yet.
    public var ratingChangeText: String? {
        guard let c = ratingChange else { return nil }
        let r = Int(c.rounded())
        if r == 0 { return "±0" }
        return r > 0 ? "+\(r)" : "−\(-r)"
    }
}
