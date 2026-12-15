import Foundation

/// The "system" around the engine: record signals → evaluate the day → save to the calendar.
///
/// Safe to use from the app and from extensions (all state lives in the App Group).
public struct EvaluationSystem: Sendable {
    public var engine: EvaluationEngine
    public var log: SignalLog
    public var store: ScoreStore
    public var calendar: Calendar

    public init(
        engine: EvaluationEngine = EvaluationEngine(),
        log: SignalLog = SignalLog(),
        store: ScoreStore = ScoreStore(),
        calendar: Calendar = .current
    ) {
        self.engine = engine
        self.log = log
        self.store = store
        self.calendar = calendar
    }

    /// Append a signal and re-score its day. Returns the fresh evaluation (nil if no goal is set).
    @discardableResult
    public func record(_ signal: Signal, goal: Goal? = GoalStore.load()) throws -> DayEvaluation? {
        try log.append(signal)
        return try reevaluate(day: DayKey(signal.timestamp, calendar: calendar), goal: goal)
    }

    @discardableResult
    public func reevaluate(day: DayKey, goal: Goal? = GoalStore.load(), now: Date = Date()) throws -> DayEvaluation? {
        guard let goal else { return nil }
        let evaluation = engine.evaluate(day: day, goal: goal, signals: log.signals(for: day), now: now)
        try store.save(evaluation)
        return evaluation
    }

    /// The chess-style review of a day (blunders, best move, score timeline). Pure; nothing is saved.
    public func review(day: DayKey, goal: Goal, now: Date = Date()) -> DayReview {
        DayReviewer(engine: engine).review(day: day, goal: goal, signals: log.signals(for: day), now: now, calendar: calendar)
    }

    public func history() -> ScoreHistory {
        store.history(threshold: engine.config.streakThreshold)
    }
}
