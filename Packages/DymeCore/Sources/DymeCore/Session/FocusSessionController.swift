import Foundation

/// The platform-agnostic state machine behind "tap sticker → focus, tap again → release".
/// The app supplies the side effects (shielding) via closures, so this stays testable.
public final class FocusSessionController: @unchecked Sendable {
    public struct Active: Codable, Hashable, Sendable {
        public var start: Date
        public var plannedMinutes: Double
        public var tagID: String?
    }

    private static let key = "dyme.activeSession"
    private let defaults: UserDefaults
    private let system: EvaluationSystem
    public var applyShield: () -> Void = {}
    public var removeShield: () -> Void = {}

    public init(system: EvaluationSystem = EvaluationSystem(), defaults: UserDefaults = AppGroup.defaults) {
        self.system = system
        self.defaults = defaults
    }

    public var active: Active? {
        guard let d = defaults.data(forKey: Self.key) else { return nil }
        return try? SignalLog.decoder.decode(Active.self, from: d)
    }

    /// Called on an accepted NFC scan. Starts a session, or ends the running one.
    @discardableResult
    public func toggle(tagID: String?, plannedMinutes: Double = 50, now: Date = Date()) throws -> DayEvaluation? {
        if active != nil { return try end(now: now) }
        start(tagID: tagID, plannedMinutes: plannedMinutes, now: now)
        return nil
    }

    public func start(tagID: String?, plannedMinutes: Double, now: Date = Date()) {
        let a = Active(start: now, plannedMinutes: plannedMinutes, tagID: tagID)
        if let d = try? SignalLog.encoder.encode(a) { defaults.set(d, forKey: Self.key) }
        applyShield()
    }

    @discardableResult
    public func end(now: Date = Date()) throws -> DayEvaluation? {
        guard let a = active else { return nil }
        defaults.removeObject(forKey: Self.key)
        removeShield()
        let elapsed = now.timeIntervalSince(a.start) / 60
        let session = FocusSession(
            start: a.start, end: now, plannedMinutes: a.plannedMinutes,
            completed: elapsed >= a.plannedMinutes, tagID: a.tagID
        )
        return try system.record(Signal(timestamp: a.start, kind: .focusSession(session)), goal: GoalStore.load(defaults))
    }
}
