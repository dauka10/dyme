import Foundation

/// Calendar-level view over saved day evaluations.
public struct ScoreHistory: Sendable {
    public var days: [DayKey: DayEvaluation]
    public var streakThreshold: Double

    public init(days: [DayKey: DayEvaluation], streakThreshold: Double = EvaluationConfig.default.streakThreshold) {
        self.days = days
        self.streakThreshold = streakThreshold
    }

    /// Consecutive qualifying days ending today. If today doesn't qualify *yet*, the count ends yesterday,
    /// so the streak isn't shown as broken in the morning.
    public func currentStreak(today: Date = Date(), calendar: Calendar = .current) -> Int {
        var streak = 0
        var cursor = calendar.startOfDay(for: today)
        if !qualifies(DayKey(cursor, calendar: calendar)) {
            guard let y = calendar.date(byAdding: .day, value: -1, to: cursor) else { return 0 }
            cursor = y
        }
        while qualifies(DayKey(cursor, calendar: calendar)) {
            streak += 1
            guard let prev = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = prev
        }
        return streak
    }

    public func average(lastDays n: Int, today: Date = Date(), calendar: Calendar = .current) -> Double? {
        let start = calendar.startOfDay(for: today)
        let scores = (0..<n).compactMap { offset -> Double? in
            guard let d = calendar.date(byAdding: .day, value: -offset, to: start) else { return nil }
            return days[DayKey(d, calendar: calendar)]?.score
        }
        return scores.isEmpty ? nil : scores.reduce(0, +) / Double(scores.count)
    }

    private func qualifies(_ key: DayKey) -> Bool {
        (days[key]?.score ?? 0) >= streakThreshold
    }
}
