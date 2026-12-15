import Foundation

/// Seeded random days for scale testing. Hand-labelled cases (BehaviorCases) set the *direction*;
/// generated days check *invariants* on thousands of inputs and feed the LLM labelling panel.
public struct BehaviorScenarioGenerator: Sendable {
    public var seed: UInt64
    public init(seed: UInt64 = 42) { self.seed = seed }

    struct RNG {
        var state: UInt64
        mutating func next() -> UInt64 {   // SplitMix64: stable across platforms and Swift versions
            state &+= 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return z ^ (z >> 31)
        }
        mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
        mutating func range(_ a: Double, _ b: Double) -> Double { a + (b - a) * unit() }
        mutating func chance(_ p: Double) -> Bool { unit() < p }
        mutating func pick<T>(_ xs: [T]) -> T { xs[Int(next() % UInt64(xs.count))] }
    }

    public func days(_ count: Int) -> [BehaviorDay] {
        var rng = RNG(state: seed)
        return (0..<count).map { _ in day(&rng) }
    }

    func day(_ r: inout RNG) -> BehaviorDay {
        var goals: [BehaviorGoal] = []
        if r.chance(0.4) { goals.append(.activeCalories(r.pick([300, 500, 600, 800, 2000]))) }
        if r.chance(0.3) { goals.append(.steps(r.pick([500, 6000, 8000, 10000, 15000]))) }
        if r.chance(0.2) { goals.append(.exerciseMinutes(r.pick([20, 30, 45, 60]))) }
        if r.chance(0.5) { goals.append(.focusMinutes(r.pick([30, 60, 120, 180, 240, 600]))) }
        if r.chance(0.15) { goals.append(.categoryMinutes(.education, r.pick([10, 20, 30]))) }
        if r.chance(0.25) { goals.append(.limit(r.pick([AppCategory.shortVideo, .socialFeed, .games, .streaming, nil]), r.pick([0, 30, 60, 120]))) }
        if r.chance(0.3) { goals.append(.sleep(bedtimeHour: r.pick([22, 23, 23.5]), hours: r.pick([7, 8, 9]))) }

        let apps: [(String, AppCategory)] = [("TikTok", .shortVideo), ("Instagram", .socialFeed), ("YouTube", .video),
            ("Netflix", .streaming), ("Clash", .games), ("News", .news), ("WhatsApp", .messaging), ("Notion", .productivity),
            ("Duolingo", .education), ("Kindle", .reading), ("Calm", .music), ("Detour apps", .userDetour), ("Goal apps", .userAligned)]
        let evaluatedAt = r.chance(0.8) ? 24 : (r.range(9, 23) * 4).rounded() / 4
        var usage: [AppUsage] = []
        for _ in 0..<Int(r.range(0, 6)) {
            let (name, cat) = r.pick(apps)
            // Usage can't happen after the moment the day is judged (24 = end of day, late night may run past it).
            let latestStart = evaluatedAt == 24 ? 26 : evaluatedAt - 0.25
            let start = (r.range(7, max(7.25, latestStart)) * 4).rounded() / 4
            let maxMinutes = evaluatedAt == 24 ? 240 : max(5, (evaluatedAt - start) * 60)
            usage.append(AppUsage(name, cat, at: start, max(5, (r.range(5, min(240, maxMinutes)) / 5).rounded() * 5),
                                  aligned: r.chance(0.1)))
        }

        var health: HealthSnapshot?
        if r.chance(0.8) {
            let worn: Double? = r.chance(0.15) ? nil : r.range(0, 18).rounded()
            var hourly: [Double]?
            if r.chance(0.6) { hourly = (0..<24).map { h in (7...22).contains(h) ? r.range(0, 1500).rounded() : 0 } }
            health = HealthSnapshot(activeCalories: r.range(0, 1200).rounded(), steps: r.range(0, 20000).rounded(),
                                    exerciseMinutes: r.range(0, 90).rounded(), stepsByHour: hourly, wornHours: worn,
                                    manualWorkout: r.chance(0.05),
                                    sleep: r.chance(0.7) ? .init(bedtimeHour: r.range(21.5, 27), hours: r.range(4, 10)) : nil)
        }
        let kind = r.chance(0.85) ? DayContext.Kind.normal : r.pick([.restDay, .sick, .travel])
        let ctx = DayContext(kind, at: evaluatedAt, focus: r.chance(0.5) ? r.range(0, 300).rounded() : 0,
                             pickups: r.chance(0.5) ? Int(r.range(20, 350)) : nil, screenTimeAvailable: r.chance(0.95))
        return BehaviorDay(goals: goals, usage: usage, health: health, context: ctx)
    }
}

extension BehaviorDay {
    /// Plain-English description for human or LLM labellers. Deliberately leaves out the engine's own verdict.
    public var narrative: String {
        var lines: [String] = []
        lines.append("Goals: " + (goals.isEmpty ? "none" : goals.map(\.label).joined(separator: "; ")) + ".")
        lines.append("Day type: \(context.kind.rawValue). Judged at \(BehaviorGoal.clock(context.evaluatedAtHour == 24 ? 23.99 : context.evaluatedAtHour)).")
        if context.focusSessionMinutes > 0 { lines.append("Focus sessions: \(Int(context.focusSessionMinutes)) min.") }
        if let p = context.pickups { lines.append("Phone pickups: \(p).") }
        if !context.screenTimeAvailable { lines.append("Screen Time data: missing.") }
        for u in usage {
            lines.append("- \(u.app) (\(u.category.rawValue)\(u.aligned ? ", user says it serves a goal" : "")): \(Int(u.minutes)) min from \(BehaviorGoal.clock(u.startHour)).")
        }
        if let h = health {
            var parts: [String] = []
            if let v = h.activeCalories { parts.append("\(Int(v)) active kcal") }
            if let v = h.steps { parts.append("\(Int(v)) steps") }
            if let v = h.exerciseMinutes { parts.append("\(Int(v)) min exercise\(h.manualWorkout ? " (typed in by hand)" : "")") }
            parts.append(h.wornHours.map { "watch worn \(Int($0)) h" } ?? "no watch")
            if let s = h.sleep { parts.append("slept \(s.hours.formatted(.number.precision(.fractionLength(1)))) h from \(BehaviorGoal.clock(s.bedtimeHour))") }
            lines.append("Health: " + parts.joined(separator: ", ") + ".")
            if let hr = h.stepsByHour { lines.append("Steps by hour: " + hr.map { String(Int($0)) }.joined(separator: " ")) }
        } else {
            lines.append("Health: no permission / no data.")
        }
        return lines.joined(separator: "\n")
    }
}
