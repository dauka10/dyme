import Foundation

/// The investor demo of "the engine rates your choices": open a detour or goal app, and once you reach the
/// threshold the engine re-rates today and the Dynamic Island shows the result.
///
/// On a real iPhone that threshold is Screen Time's (`MonitorEvents`, e.g. one hour of detour apps).
/// A demo can't wait an hour, so the clock is compressed: **15 real seconds stand for one hour**.
/// Only the waiting is compressed. The engine scores a full hour, exactly as it would for real usage.
public enum DetourDemo {
    /// Real seconds that stand for one hour of app use in the demo.
    public static let secondsPerDemoHour: TimeInterval = 15
    /// The usage the engine is asked to rate when the demo threshold is reached.
    public static let thresholdMinutes: Double = 60

    /// Demo minutes that have passed after `seconds` of real time (15 s → 60 min).
    public static func demoMinutes(afterRealSeconds seconds: TimeInterval) -> Double {
        max(seconds, 0) / secondsPerDemoHour * 60
    }

    /// The apps the demo opens. The Simulator can't install App Store apps, so the demo opens their websites.
    public enum App: String, Codable, CaseIterable, Hashable, Sendable {
        case instagram, linkedin

        public var name: String {
            switch self {
            case .instagram: "Instagram"
            case .linkedin: "LinkedIn"
            }
        }

        public var url: URL {
            switch self {
            case .instagram: URL(string: "https://www.instagram.com")!
            case .linkedin: URL(string: "https://www.linkedin.com")!
            }
        }

        /// SF Symbol for the island (not the app's logo).
        public var systemImage: String {
            switch self {
            case .instagram: "play.rectangle.on.rectangle"
            case .linkedin: "briefcase"
            }
        }

        /// How the demo family set this app up: Instagram is in their detour list, LinkedIn in their goal
        /// apps (say, a job search). The engine rates the same hour very differently.
        public var isGoalApp: Bool { self == .linkedin }

        public var roleText: String { isGoalApp ? "goal app" : "detour app" }

        /// What Screen Time would report at the threshold: `minutes` of this app's group.
        public func signal(minutes: Double, at time: Date) -> Signal {
            Signal(timestamp: time, kind: isGoalApp
                   ? .alignedUsage(minutes: minutes, source: .deviceActivityThreshold)
                   : .detourUsage(minutes: minutes, source: .deviceActivityThreshold))
        }
    }

    /// What the engine said about the hour: the change to today's rating and the finding that moved it most.
    public struct Outcome: Codable, Hashable, Sendable {
        /// Change to today's rating caused by this hour (after − before).
        public var ratingChange: Double
        public var headline: String

        public init(ratingChange: Double, headline: String) {
            self.ratingChange = ratingChange
            self.headline = headline
        }

        /// Compares today's verdict before and after the hour was recorded.
        public init(before: BehaviorVerdict?, after: BehaviorVerdict) {
            let change = after.delta - (before?.delta ?? 0)
            ratingChange = change
            var old: [BehaviorFinding.Kind: Double] = [:]
            for f in before?.findings ?? [] { old[f.kind, default: 0] += f.points }
            // Explain the change with the finding that moved most in the same direction as the rating, preferring
            // one that is itself a reward (for a rise) or a penalty (for a drop): "focus goal 60% done", not
            // "detours now weigh a little less".
            let moved: [(finding: BehaviorFinding, shift: Double)] = after.findings
                .map { (finding: $0, shift: $0.points - (old[$0.kind] ?? 0)) }
                .filter { abs($0.shift) >= 0.05 }
                .sorted { abs($0.shift) > abs($1.shift) }
            let sameWay = moved.filter { ($0.shift < 0) == (change < 0) }
            let best = sameWay.first { ($0.finding.points < 0) == (change < 0) } ?? sameWay.first
            headline = (best ?? moved.first)?.finding.message
                ?? after.findings.first(where: { $0.points != 0 })?.message
                ?? "No change: this hour didn't move today's rating."
        }

        /// "+4", "−3" or "±0", whole points.
        public var ratingChangeText: String {
            let r = Int(ratingChange.rounded())
            if r == 0 { return "±0" }
            return r > 0 ? "+\(r)" : "−\(-r)"
        }
    }

    /// Rates `app` for one hour on top of everything recorded today, without saving anything: the demo can run
    /// again and again with the same result, and the user's stored rating never moves because of it.
    public static func rate(_ app: App, system: BehaviorSystem, health: HealthSnapshot?, now: Date = Date()) -> Outcome {
        let day = DayKey(now, calendar: system.calendar)
        let recorded = system.signals(for: day)
        func verdict(_ signals: [Signal]) -> BehaviorVerdict {
            system.engine.evaluate(BehaviorDayBuilder.build(
                day: day, goals: system.store.goals, signals: signals, health: health,
                kind: system.store.kind(for: day), screenTimeAvailable: true, now: now, calendar: system.calendar))
        }
        return Outcome(before: verdict(recorded),
                       after: verdict(recorded + [app.signal(minutes: thresholdMinutes, at: now)]))
    }

    /// What the Live Activity shows during the demo: a countdown to the threshold, then the engine's outcome.
    public struct LiveState: Codable, Hashable, Sendable {
        public var app: App
        public var start: Date
        public var evaluateAt: Date
        public var outcome: Outcome?

        public init(app: App, start: Date, outcome: Outcome? = nil) {
            self.app = app
            self.start = start
            evaluateAt = start.addingTimeInterval(DetourDemo.secondsPerDemoHour)
            self.outcome = outcome
        }
    }
}
