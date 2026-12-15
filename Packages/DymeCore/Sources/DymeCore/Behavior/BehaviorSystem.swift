import Foundation

/// Turns what the app actually records (the signal log + HealthKit) into a `BehaviorDay`.
///
/// On iPhone, DeviceActivityMonitor only reports "your detour apps crossed N minutes" at the
/// moment the threshold fires, so usage arrives as `.userDetour` / `.userAligned` blocks that end
/// at the signal's timestamp.
public enum BehaviorDayBuilder {
    public static func build(
        day: DayKey,
        goals: [BehaviorGoal],
        signals: [Signal],
        health: HealthSnapshot?,
        kind: DayContext.Kind,
        screenTimeAvailable: Bool,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> BehaviorDay {
        let start = day.date(calendar: calendar) ?? calendar.startOfDay(for: now)
        func hour(_ d: Date) -> Double { d.timeIntervalSince(start) / 3600 }

        var usage: [AppUsage] = []
        var focus = 0.0
        for s in signals {
            switch s.kind {
            case .focusSession(let f):
                focus += f.completed ? f.minutes : f.minutes * 0.5
            case .detourUsage(let m, _):
                usage.append(AppUsage("Detour apps", .userDetour, at: max(0, hour(s.timestamp) - m / 60), m))
            case .alignedUsage(let m, _):
                usage.append(AppUsage("Goal apps", .userAligned, at: max(0, hour(s.timestamp) - m / 60), m))
            case .reading(let r):
                usage.append(AppUsage("Dyme reader", .reading, at: max(0, hour(s.timestamp) - r.activeMinutes / 60), r.activeMinutes))
            case .shieldEncounter:
                break
            }
        }
        let today = DayKey(now, calendar: calendar) == day
        let context = DayContext(kind, at: today ? min(24, hour(now)) : 24, focus: focus,
                                 screenTimeAvailable: screenTimeAvailable)
        return BehaviorDay(goals: goals, usage: usage, health: health, context: context)
    }
}

/// App Group storage for the behaviour layer: goals, the day's context, and one verdict per day.
/// The rating is 1000 + the sum of stored daily deltas, so re-scoring a day never double-counts.
public final class BehaviorStore: @unchecked Sendable {
    public struct DayRecord: Codable, Hashable, Sendable {
        public var verdict: BehaviorVerdict
        public var kind: DayContext.Kind
    }

    private let defaults: UserDefaults
    private let url: URL
    private let lock = NSLock()
    private var days: [String: DayRecord]
    public static let startingRating = 1000.0

    public init(defaults: UserDefaults = AppGroup.defaults,
                url: URL = AppGroup.containerURL.appendingPathComponent("behavior.json")) {
        self.defaults = defaults
        self.url = url
        days = (try? Data(contentsOf: url)).flatMap { try? SignalLog.decoder.decode([String: DayRecord].self, from: $0) } ?? [:]
    }

    // Goals
    private static let goalsKey = "dyme.behaviorGoals"
    public var goals: [BehaviorGoal] {
        get { defaults.data(forKey: Self.goalsKey).flatMap { try? SignalLog.decoder.decode([BehaviorGoal].self, from: $0) } ?? [] }
        set { defaults.set(try? SignalLog.encoder.encode(newValue), forKey: Self.goalsKey) }
    }

    // Context ("today I'm sick"), per day
    private static func kindKey(_ d: DayKey) -> String { "dyme.dayKind.\(d.rawValue)" }
    public func kind(for day: DayKey) -> DayContext.Kind {
        defaults.string(forKey: Self.kindKey(day)).flatMap(DayContext.Kind.init(rawValue:)) ?? .normal
    }
    public func setKind(_ kind: DayContext.Kind, for day: DayKey) {
        defaults.set(kind.rawValue, forKey: Self.kindKey(day))
    }

    // Verdicts and rating
    public func save(_ verdict: BehaviorVerdict, kind: DayContext.Kind, for day: DayKey) throws {
        lock.lock(); defer { lock.unlock() }
        days[day.rawValue] = DayRecord(verdict: verdict, kind: kind)
        try SignalLog.encoder.encode(days).write(to: url, options: .atomic)
    }

    public func record(for day: DayKey) -> DayRecord? {
        lock.lock(); defer { lock.unlock() }
        return days[day.rawValue]
    }

    public func all() -> [DayKey: DayRecord] {
        lock.lock(); defer { lock.unlock() }
        return Dictionary(uniqueKeysWithValues: days.compactMap { k, v in DayKey(rawValue: k).map { ($0, v) } })
    }

    /// Running rating after every stored day (including today's provisional verdict).
    public var rating: BehaviorRating {
        var r = BehaviorRating(value: Self.startingRating)
        for (_, rec) in all().sorted(by: { $0.key < $1.key }) { r.apply(rec.verdict) }
        return r
    }
}

/// record → build day → evaluate → store, mirroring `EvaluationSystem`.
public struct BehaviorSystem: Sendable {
    public var engine: BehaviorEngine
    public var log: SignalLog
    public var store: BehaviorStore
    public var calendar: Calendar

    public init(engine: BehaviorEngine = .init(), log: SignalLog = SignalLog(), store: BehaviorStore = BehaviorStore(),
                calendar: Calendar = .current) {
        self.engine = engine
        self.log = log
        self.store = store
        self.calendar = calendar
    }

    /// A behaviour day runs 05:00 → 05:00, so scrolling at 01:00 counts as late night on the evening it
    /// belongs to (the builder places it at hour 25), not as the start of the next day.
    public static let dayStartHour = 5.0

    public func signals(for day: DayKey) -> [Signal] {
        guard let start = day.date(calendar: calendar),
              let next = calendar.date(byAdding: .day, value: 1, to: start) else { return log.signals(for: day) }
        let cut = start.addingTimeInterval(Self.dayStartHour * 3600)
        let nextCut = next.addingTimeInterval(Self.dayStartHour * 3600)
        return log.signals(for: day).filter { $0.timestamp >= cut }
            + log.signals(for: DayKey(next, calendar: calendar)).filter { $0.timestamp < nextCut }
    }

    @discardableResult
    public func evaluate(day: DayKey, health: HealthSnapshot?, screenTimeAvailable: Bool = true, now: Date = Date()) throws -> BehaviorVerdict {
        let kind = store.kind(for: day)
        let built = BehaviorDayBuilder.build(day: day, goals: store.goals, signals: signals(for: day), health: health,
                                             kind: kind, screenTimeAvailable: screenTimeAvailable, now: now, calendar: calendar)
        let verdict = engine.evaluate(built)
        try store.save(verdict, kind: kind, for: day)
        return verdict
    }
}
