import Foundation

public struct BehaviorConfig: Codable, Hashable, Sendable {
    // Rewards
    public var rewardPool: Double = 20          // shared by all measurable goals
    public var allMetBonus: Double = 3          // only with 2+ goals
    public var limitRewardShare: Double = 0.5   // keeping a limit earns less than achieving something
    public var trivialRewardShare: Double = 0.3
    public var partialCreditFrom: Double = 0.3  // progress below this earns nothing
    /// A missed goal earns at most this share of a met one, so the finish line still matters.
    public var partialCreditMax: Double = 0.6

    // Displacement: detour time while a goal went unmet
    public var displacementPerGoal: Double = 20
    public var displacementCap: Double = 24
    public var detourGraceMinutes: Double = 30
    public var detourScaleMinutes: Double = 120
    public var movingStepsPerHour: Double = 500   // walking / treadmill while watching
    public var stillStepsPerHour: Double = 60     // "the watch did not move"

    // Excess leisure even when goals are met
    public var leisureGraceMinutes: Double = 120
    public var exemptLeisureGraceMinutes: Double = 300
    public var excessMax: Double = 14

    public var limitMax: Double = 20
    public var restDayLimitFactor: Double = 0.6
    public var substitutionMax: Double = 8

    public var defaultLateHour: Double = 24.5
    public var lateNightMax: Double = 10        // with a sleep goal; half without
    public var sleepShortPenalty: Double = 5

    public var fragmentationPickups: Double = 100
    public var fragmentationMax: Double = 6

    /// 0 = progress-only (no penalties ever), 1 = full penalties. Mirrors EvaluationConfig.penaltyMode.
    public var penaltyScale: Double = 1
    public var maxDelta: Double = 30

    // Plausibility
    public var realisticCap: [String: Double] = ["kcal": 1000, "steps": 25000, "exercise": 120, "focus": 480]
    public var trivialFloor: [String: Double] = ["kcal": 150, "steps": 3000, "exercise": 10, "focus": 20]
    public var maxDailyUsageMinutes: Double = 20 * 60
    public var maxDailySteps: Double = 50000
    public var maxFocusSessionMinutes: Double = 9 * 60

    public init() {}
    public static let `default` = BehaviorConfig()
}

/// Judges one day of cross-app behaviour against the user's goals and returns a rating change.
///
/// Principles (each one came out of the calibration cases in BehaviorCases.swift):
/// 1. Judge the *conflict* between intent and behaviour, not screen time itself. 5 h of TikTok
///    is only "doomscrolling" when it pushed out a goal the user set.
/// 2. No data → no verdict. A watch on the charger is not a lazy day.
/// 3. Context (sick, rest day, travel) switches penalties off, never rewards.
/// 4. Don't judge before the day is over: penalties scale up as the evening approaches.
/// 5. Goals are capped to plausible values so a heroic target can't produce a guaranteed penalty,
///    and trivial goals earn little so sandbagging doesn't pay.
/// 6. "Aligned" tags are believed in proportion to how often that category is abused.
public struct BehaviorEngine: Sendable {
    public var config: BehaviorConfig
    public init(config: BehaviorConfig = .default) { self.config = config }

    struct GoalStatus {
        var goal: BehaviorGoal
        var progress: Double?      // nil = unmeasurable
        var confidence: Double
        var rewardShare: Double
        var displaceable: Bool     // detours can push this goal out
        var isMove: Bool
    }

    public func evaluate(_ day: BehaviorDay) -> BehaviorVerdict {
        var f: [BehaviorFinding] = []
        let ctx = day.context
        let h = day.health

        // 0. Sanity: impossible data never moves the rating.
        let totalUsage = day.usage.reduce(0) { $0 + $1.minutes }
        if totalUsage > config.maxDailyUsageMinutes {
            return verdict([.init(kind: .dataAnomaly, points: 0, message: "\(Int(totalUsage / 60)) h of app use in one day is not possible; skipping.")])
        }
        if let s = h?.steps, s > config.maxDailySteps {
            return verdict([.init(kind: .dataAnomaly, points: 0, message: "\(Int(s)) steps looks like a shaken phone, not a walk; skipping.")])
        }
        if ctx.focusSessionMinutes > config.maxFocusSessionMinutes {
            return verdict([.init(kind: .dataAnomaly, points: 0, message: "A \(Int(ctx.focusSessionMinutes / 60)) h focus session was probably left running; skipping.")])
        }

        let sleepGoal = day.goals.compactMap { g -> (Double, Double)? in
            if case .sleep(let b, let hrs) = g { return (b, hrs) }
            return nil
        }.first
        let lateHour = sleepGoal?.0 ?? config.defaultLateHour

        // 1. Detour accounting.
        var dayDetour = 0.0, lateDetour = 0.0, moveRelevantDetour = 0.0, movingDetour = 0.0
        var stillDetour = 0.0
        var byCategory: [AppCategory: Double] = [:]
        var biggestFeedBlock = 0.0
        var distrusted: [String] = []
        for u in day.usage {
            var w = u.category.detourWeight
            if u.aligned {
                w *= 1 - u.category.alignedTagTrust
                if u.category.alignedTagTrust < 0.6, u.minutes >= 60 { distrusted.append(u.app) }
            }
            let eff = u.minutes * w
            guard eff > 0 else { continue }
            byCategory[u.category, default: 0] += eff
            let lateShare = u.minutes > 0 ? max(0, min(u.endHour, 48) - max(u.startHour, lateHour)) * 60 / u.minutes : 0
            let late = eff * min(1, lateShare)
            lateDetour += late
            dayDetour += eff - late
            switch movement(during: u, health: h) {
            case .moving: movingDetour += eff
            case .still: stillDetour += eff; moveRelevantDetour += eff - late
            case .unknown: moveRelevantDetour += eff - late
            }
            if [.shortVideo, .socialFeed, .userDetour].contains(u.category) { biggestFeedBlock = max(biggestFeedBlock, eff) }
        }
        let totalDetour = dayDetour + lateDetour
        if movingDetour >= 30 {
            f.append(.init(kind: .movingWhileWatching, points: 0, message: "\(Int(movingDetour)) min of watching happened while you were moving, so it didn't cost your move goal."))
        }
        if !distrusted.isEmpty {
            f.append(.init(kind: .distrustedTag, points: 0, message: "\(distrusted.joined(separator: ", ")) is tagged as goal work, but feed apps only get partial trust."))
        }

        // 2. Goal status.
        let statuses = day.goals.map { status(of: $0, day: day, findings: &f) }

        if day.goals.isEmpty {
            f.append(.init(kind: .noGoals, points: 0, message: "No goals set, so there is nothing to judge the day against."))
        }

        // How much of the day is over: penalties for unmet goals grow toward the evening.
        let dayDone = ctx.evaluatedAtHour >= 22 ? 1 : pow(max(0, (ctx.evaluatedAtHour - 8) / 14), 2)
        if dayDone < 1 && statuses.contains(where: { ($0.progress ?? 1) < 1 }) {
            f.append(.init(kind: .pending, points: 0, message: "It's \(BehaviorGoal.clock(ctx.evaluatedAtHour)); there is still time for the unmet goals."))
        }

        let sick = ctx.kind == .sick
        if ctx.kind != .normal {
            f.append(.init(kind: .contextExempt, points: 0, message: "\(ctx.kind.rawValue): \(sick ? "no penalties today" : "goal misses are not penalised")."))
        }

        // 3. Rewards.
        let measurable = statuses.filter { $0.progress != nil }
        let unit = measurable.isEmpty ? 0 : config.rewardPool / Double(measurable.count)
        var substitutedLimits = Set<Int>()
        for (i, s) in statuses.enumerated() {
            guard let p = s.progress else { continue }
            if case .limit(let c?, let lim) = s.goal, p >= 1 {
                let other = byCategory.filter { $0.key != c }.values.reduce(0, +)
                if other >= max(45, lim) {
                    substitutedLimits.insert(i)
                    let pts = sick ? 0 : -config.substitutionMax * sat(other / 180)
                    f.append(.init(kind: .substitution, points: pts, message: "Kept \(c.displayName) under \(Int(lim)) min, but \(Int(other)) min moved to other feeds."))
                    continue
                }
            }
            let curve = p >= 1 ? 1 : config.partialCreditMax * max(0, (p - config.partialCreditFrom) / (1 - config.partialCreditFrom))
            let pts = unit * s.rewardShare * curve * s.confidence
            if case .limit = s.goal {
                if p >= 1 { f.append(.init(kind: .limitKept, points: pts, message: "Stayed \(s.goal.label).")) }
            } else if p >= 1 {
                f.append(.init(kind: .goalMet, points: pts, message: "Goal met: \(s.goal.label)."))
            } else if pts > 0 {
                f.append(.init(kind: .goalProgress, points: pts, message: "\(Int(p * 100))% done: \(s.goal.label)."))
            }
        }
        if measurable.count >= 2, measurable.allSatisfy({ ($0.progress ?? 0) >= 1 }), substitutedLimits.isEmpty,
           totalDetour <= config.leisureGraceMinutes {
            f.append(.init(kind: .goalMet, points: config.allMetBonus, message: "Every goal met."))
        }

        // 4. Penalties.
        if !sick {
            // 4a. Displacement: detours while a goal went unmet.
            var displacement = 0.0
            for s in statuses where s.displaceable {
                guard let p = s.progress, p < 1 else { continue }
                if ctx.kind == .restDay || (ctx.kind == .travel && s.isMove) { continue }
                let detour = s.isMove ? moveRelevantDetour : dayDetour
                let d = max(0, detour - config.detourGraceMinutes)
                guard d > 0 else { continue }
                // Confidence discounts a penalty only when the measurement itself is doubtful (watch data).
                // Focus evidence is already discounted in its minutes; discounting again made better
                // evidence produce a bigger penalty (found by BehaviorInvariantTests).
                let trust = s.isMove ? s.confidence : 1
                let pts = config.displacementPerGoal * (1 - p) * sat(d / config.detourScaleMinutes) * trust * dayDone
                guard pts > 0 else { continue }
                displacement += pts
                f.append(.init(kind: .displacement, points: -pts, message: "\(Int(detour)) min of detours while \(s.goal.label) stayed at \(Int(p * 100))%."))
            }
            if displacement > config.displacementCap {
                let scale = config.displacementCap / displacement
                for i in f.indices where f[i].kind == .displacement { f[i].points *= scale }
                displacement = config.displacementCap
            }
            if displacement >= 6, biggestFeedBlock >= 60 {
                let still = stillDetour >= 60 ? " and your watch barely registered movement" : ""
                f.append(.init(kind: .doomscroll, points: 0, message: "Doomscrolling: a \(Int(biggestFeedBlock)) min feed session\(still) while a goal was waiting."))
            }

            // 4b. Excess leisure. Charged only above what displacement already took, so the total leisure
            // cost is max(displacement, excess): toggling between the two would let extra scrolling or
            // extra progress move the rating the wrong way (found by BehaviorInvariantTests).
            if statuses.contains(where: { if case .limit = $0.goal { return false }; return true }) {
                let grace = ctx.kind == .normal ? config.leisureGraceMinutes : config.exemptLeisureGraceMinutes
                if totalDetour > grace {
                    let pts = config.excessMax * sat((totalDetour - grace) / 120) * dayDone - displacement
                    if pts > 0 { // no thresholds here: a cut-off makes the rating jump the wrong way
                        f.append(.init(kind: .excessLeisure, points: -pts, message: "\(Int(totalDetour)) min of detours is past the \(Int(grace)) min that a good day earns."))
                    }
                }
            }

            // 4c. Limits.
            for (i, s) in statuses.enumerated() {
                guard case .limit(let c, let lim) = s.goal, !substitutedLimits.contains(i) else { continue }
                let used = limitUsage(c, day: day, byCategory: byCategory)
                let over = used - lim
                guard over > max(5, 0.25 * lim) else { continue }
                let soften = ctx.kind == .restDay ? config.restDayLimitFactor : 1
                var pts = config.limitMax * sat(over / max(lim, 30) / 1.5) * soften
                // Never cheaper than dodging the limit through other feeds (substitution).
                if let c {
                    let other = byCategory.filter { $0.key != c }.values.reduce(0, +)
                    if other >= max(45, lim) { pts = max(pts, config.substitutionMax * sat(other / 180)) }
                }
                f.append(.init(kind: .limitExceeded, points: -pts, message: "\(Int(used)) min against a limit of \(Int(lim))."))
            }

            // 4d. Late night.
            if ctx.kind != .travel, lateDetour >= 10 {
                let max = sleepGoal == nil ? config.lateNightMax / 2 : config.lateNightMax
                let pts = max * sat(lateDetour / 60)
                f.append(.init(kind: .lateNight, points: -pts, message: "\(Int(lateDetour)) min of detours after \(BehaviorGoal.clock(lateHour))."))
                if let (_, target) = sleepGoal, let slept = h?.sleep?.hours, slept < target - 1 {
                    f.append(.init(kind: .sleepShort, points: -config.sleepShortPenalty, message: "Slept \(slept.formatted()) h of \(target.formatted()) after late scrolling."))
                }
            }

            // 4e. Fragmented attention while a focus goal was set.
            if let pickups = ctx.pickups, Double(pickups) > config.fragmentationPickups,
               day.goals.contains(where: { if case .focusMinutes = $0 { return true }; return false }) {
                let pts = config.fragmentationMax * sat((Double(pickups) - config.fragmentationPickups) / 150)
                f.append(.init(kind: .fragmentation, points: -pts, message: "\(pickups) pickups broke up your focus."))
            }
        }

        return verdict(f)
    }

    // MARK: - Goals

    private func status(of goal: BehaviorGoal, day: BehaviorDay, findings f: inout [BehaviorFinding]) -> GoalStatus {
        let h = day.health
        let ctx = day.context
        var s = GoalStatus(goal: goal, progress: nil, confidence: 1, rewardShare: 1, displaceable: true, isMove: false)

        func plausible(_ key: String, _ target: Double) -> Double {
            if let cap = config.realisticCap[key], target > cap {
                f.append(.init(kind: .unrealisticGoal, points: 0, message: "\(goal.label) is above what most people can do daily; judged against \(Int(cap))."))
                return cap
            }
            if let floor = config.trivialFloor[key], target < floor {
                f.append(.init(kind: .trivialGoal, points: 0, message: "\(goal.label) is very easy, so it earns less."))
                s.rewardShare = config.trivialRewardShare
            }
            return target
        }
        func noData(_ why: String) {
            f.append(.init(kind: .insufficientData, points: 0, message: "Can't judge \(goal.label): \(why)."))
        }
        /// Watch-based confidence: phone-only calorie estimates are weak, a watch worn 12 h+ is full trust.
        func wristConfidence(phoneOnly: Double) -> Double {
            guard let worn = h?.wornHours else { return phoneOnly }
            var c = min(1, worn / 12)
            if h?.manualWorkout == true { c = min(c, 0.7) }
            return c
        }

        switch goal {
        case .activeCalories(let t):
            s.isMove = true
            let target = plausible("kcal", t)
            guard let v = h?.activeCalories else { noData("no Health data"); break }
            s.confidence = h?.manualWorkout == true ? 0.5 : wristConfidence(phoneOnly: 0.6)
            if s.confidence < 0.35 { noData("the watch was worn only \(Int(h?.wornHours ?? 0)) h"); break }
            s.progress = v / target
        case .steps(let t):
            s.isMove = true
            let target = plausible("steps", t)
            guard let v = h?.steps else { noData("no Health data"); break }
            s.confidence = h?.manualWorkout == true ? 0.5 : 1 // phone and watch both count steps
            s.progress = v / target
        case .exerciseMinutes(let t):
            s.isMove = true
            let target = plausible("exercise", t)
            guard let v = h?.exerciseMinutes else { noData("no Health data"); break }
            s.confidence = h?.manualWorkout == true ? 0.5 : wristConfidence(phoneOnly: 0.6)
            if s.confidence < 0.35 { noData("the watch was worn only \(Int(h?.wornHours ?? 0)) h"); break }
            s.progress = v / target
        case .focusMinutes(let t):
            let target = plausible("focus", t)
            if !ctx.screenTimeAvailable && ctx.focusSessionMinutes == 0 { noData("Screen Time data is missing"); break }
            // Evidence is weighted by how much we can see: NFC sessions fully, app time at 0.65, tags at 0.5.
            var minutes = ctx.focusSessionMinutes, trusted = ctx.focusSessionMinutes
            for u in day.usage {
                let m = u.aligned ? u.minutes * 0.7 * taggedCredit(u.category) : u.minutes * u.category.focusCredit
                minutes += m
                trusted += m * (u.aligned ? 0.5 : 0.65)
            }
            s.progress = minutes / target
            if minutes > 0 { s.confidence = trusted / minutes }
        case .categoryMinutes(let c, let t):
            if !ctx.screenTimeAvailable { noData("Screen Time data is missing"); break }
            var minutes = 0.0, trusted = 0.0
            for u in day.usage {
                let m = u.category == c ? u.minutes : (u.aligned ? u.minutes * taggedCredit(u.category) : 0)
                minutes += m
                trusted += u.category == c ? m : m * 0.5
            }
            s.progress = minutes / max(1, t)
            if minutes > 0 { s.confidence = trusted / minutes }
        case .limit(let c, let lim):
            s.displaceable = false
            s.rewardShare = config.limitRewardShare
            if !ctx.screenTimeAvailable { noData("Screen Time data is missing"); break }
            var byCategory: [AppCategory: Double] = [:]
            for u in day.usage { byCategory[u.category, default: 0] += u.minutes * u.category.detourWeight }
            let used = limitUsage(c, day: day, byCategory: byCategory)
            s.progress = used <= lim + max(5, 0.1 * lim) ? 1 : 0
        case .sleep(let bed, let hrs):
            s.displaceable = false
            guard let sl = h?.sleep else {
                if ctx.evaluatedAtHour < 24 {
                    f.append(.init(kind: .pending, points: 0, message: "Tonight's sleep is judged tomorrow morning."))
                } else {
                    noData("no sleep data")
                }
                break
            }
            let lateBy = max(0, sl.bedtimeHour - bed - 0.5)
            s.progress = min(1, sl.hours / hrs) * max(0, 1 - lateBy / 1.5)
            if s.progress! >= 0.95 { s.progress = 1 }
        }
        return s
    }

    /// Tags on feed apps (trust < 0.6) earn no goal credit at all: "TikTok is research" is the easiest loophole.
    private func taggedCredit(_ c: AppCategory) -> Double { c.alignedTagTrust < 0.6 ? 0 : c.alignedTagTrust }

    private func limitUsage(_ c: AppCategory?, day: BehaviorDay, byCategory: [AppCategory: Double]) -> Double {
        if let c { return day.usage.filter { $0.category == c }.reduce(0) { $0 + $1.minutes } }
        return byCategory.values.reduce(0, +)
    }

    // MARK: - Helpers

    enum Movement { case moving, still, unknown }

    private func movement(during u: AppUsage, health: HealthSnapshot?) -> Movement {
        guard let hourly = health?.stepsByHour, hourly.count == 24, u.startHour < 24 else { return .unknown }
        let first = Int(u.startHour), last = min(23, Int(max(u.startHour, u.endHour - 0.001)))
        let hours = hourly[first...last]
        let avg = hours.reduce(0, +) / Double(hours.count)
        if avg >= config.movingStepsPerHour { return .moving }
        if avg <= config.stillStepsPerHour { return .still }
        return .unknown
    }

    private func sat(_ x: Double) -> Double { 1 - exp(-max(0, x)) }

    private func verdict(_ findings: [BehaviorFinding]) -> BehaviorVerdict {
        let rewards = findings.filter { $0.points > 0 }.reduce(0) { $0 + $1.points }
        let penalties = -findings.filter { $0.points < 0 }.reduce(0) { $0 + $1.points } * config.penaltyScale
        let raw = rewards - penalties
        let delta = (min(config.maxDelta, max(-config.maxDelta, raw)) * 10).rounded() / 10
        return BehaviorVerdict(delta: delta, band: .init(delta: delta), rewards: rewards, penalties: penalties, findings: findings)
    }
}
