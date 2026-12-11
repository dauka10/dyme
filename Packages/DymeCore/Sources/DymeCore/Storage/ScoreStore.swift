import Foundation

/// Persists one `DayEvaluation` per calendar day (the score calendar), plus the active goal.
/// Stored on device only. See docs/OPPORTUNITIES.md for why we don't sync yet.
public final class ScoreStore: @unchecked Sendable {
    public let url: URL
    private let lock = NSLock()
    private var cache: [String: DayEvaluation]

    public init(url: URL = AppGroup.containerURL.appendingPathComponent("scores.json")) {
        self.url = url
        if let data = try? Data(contentsOf: url),
           let decoded = try? SignalLog.decoder.decode([String: DayEvaluation].self, from: data) {
            cache = decoded
        } else {
            cache = [:]
        }
    }

    public func save(_ evaluation: DayEvaluation) throws {
        lock.lock(); defer { lock.unlock() }
        cache[evaluation.day.rawValue] = evaluation
        let data = try SignalLog.encoder.encode(cache)
        try data.write(to: url, options: .atomic)
    }

    public func evaluation(for day: DayKey) -> DayEvaluation? {
        lock.lock(); defer { lock.unlock() }
        return cache[day.rawValue]
    }

    public func all() -> [DayKey: DayEvaluation] {
        lock.lock(); defer { lock.unlock() }
        return Dictionary(uniqueKeysWithValues: cache.values.map { ($0.day, $0) })
    }

    public func history(threshold: Double = EvaluationConfig.default.streakThreshold) -> ScoreHistory {
        ScoreHistory(days: all(), streakThreshold: threshold)
    }
}

/// Active goal persisted in shared defaults so extensions can read it.
public enum GoalStore {
    private static let key = "dyme.activeGoal"

    public static func load(_ defaults: UserDefaults = AppGroup.defaults) -> Goal? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? SignalLog.decoder.decode(Goal.self, from: data)
    }

    public static func save(_ goal: Goal, _ defaults: UserDefaults = AppGroup.defaults) {
        if let data = try? SignalLog.encoder.encode(goal) { defaults.set(data, forKey: key) }
    }
}
