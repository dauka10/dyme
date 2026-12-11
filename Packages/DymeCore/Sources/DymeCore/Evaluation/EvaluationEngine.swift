import Foundation

/// Pure, deterministic scorer: (goal, signals of one day, config) → DayEvaluation.
///
/// No I/O happens here, so it is trivially testable and can run inside any extension.
///
/// Scoring model
/// -------------
/// Each component saturates with diminishing returns: `1 - exp(-x / k)`, where
/// `k = targetShare * goal.dailyTargetMinutes / 2`, so hitting the component's share
/// of the target gives ~86% of its credit and grinding beyond that adds little.
///
///   score = 100 * Σ wᵢ·cᵢ / Σ wᵢ   (over the components that have data)
///           − penalty(detourMinutes)   (only in .gentle / .strict)
public struct EvaluationEngine: Sendable {
    public var config: EvaluationConfig
    public var relevance: any RelevanceScorer

    public init(config: EvaluationConfig = .default, relevance: any RelevanceScorer = KeywordRelevanceScorer()) {
        self.config = config
        self.relevance = relevance
    }

    public func evaluate(day: DayKey, goal: Goal, signals: [Signal], now: Date = Date()) -> DayEvaluation {
        var flags: [DayEvaluation.Flag] = []
        var t = DayEvaluation.Totals(
            focusMinutes: 0, completedSessions: 0, brokenSessions: 0,
            readingMinutes: 0, creditedReadingMinutes: 0,
            alignedMinutes: 0, detourMinutes: 0,
            shieldsResisted: 0, shieldsTotal: 0
        )
        var creditedFocusMinutes = 0.0

        for signal in signals {
            switch signal.kind {
            case .focusSession(let s):
                t.focusMinutes += s.minutes
                if s.completed {
                    t.completedSessions += 1
                    creditedFocusMinutes += s.minutes
                } else {
                    t.brokenSessions += 1
                    creditedFocusMinutes += s.minutes * config.brokenSessionCredit
                }
            case .alignedUsage(let minutes, _):
                t.alignedMinutes += max(0, minutes)
            case .detourUsage(let minutes, _):
                t.detourMinutes += max(0, minutes)
            case .reading(let r):
                t.readingMinutes += r.activeMinutes
                let (credit, readingFlags) = creditedMinutes(for: r, goal: goal)
                t.creditedReadingMinutes += credit
                flags += readingFlags
            case .shieldEncounter(let resisted):
                t.shieldsTotal += 1
                if resisted { t.shieldsResisted += 1 }
            }
        }

        let target = max(1, goal.dailyTargetMinutes)
        let components = DayEvaluation.Components(
            focus: saturate(creditedFocusMinutes, share: config.focusTargetShare, target: target),
            reading: saturate(t.creditedReadingMinutes, share: config.readingTargetShare, target: target),
            alignment: saturate(t.alignedMinutes, share: config.alignmentTargetShare, target: target),
            // Laplace-smoothed so one encounter doesn't swing the day to 0 or 100.
            resistance: t.shieldsTotal == 0 ? nil
                : (Double(t.shieldsResisted) + 1) / (Double(t.shieldsTotal) + 2)
        )

        var weighted = config.focusWeight * components.focus
            + config.readingWeight * components.reading
            + config.alignmentWeight * components.alignment
        var weightSum = config.focusWeight + config.readingWeight + config.alignmentWeight
        if let r = components.resistance {
            weighted += config.resistanceWeight * r
            weightSum += config.resistanceWeight
        }
        let base = weightSum > 0 ? 100 * weighted / weightSum : 0

        let penalty = penalty(forDetourMinutes: t.detourMinutes)
        let score = min(100, max(0, base - penalty))

        return DayEvaluation(
            day: day,
            goalID: goal.id,
            score: (score * 10).rounded() / 10,
            grade: .init(score: score),
            components: components,
            totals: t,
            penaltyApplied: (penalty * 10).rounded() / 10,
            flags: flags,
            insights: insights(totals: t, components: components, goal: goal),
            evaluatedAt: now
        )
    }

    // MARK: - Reading credit (anti-gaming lives here)

    func creditedMinutes(for r: ReadingSession, goal: Goal) -> (Double, [DayEvaluation.Flag]) {
        guard r.activeMinutes > 0 else { return (0, []) }
        var flags: [DayEvaluation.Flag] = []

        // 1. Pace plausibility.
        var pace = 1.0
        if r.estimatedWords == 0 {
            pace = config.scannedDocumentPaceFactor
        } else {
            let wpm = r.wordsPerMinute
            if wpm > config.maxPlausibleWPM {
                pace = config.maxPlausibleWPM / wpm
                flags.append(.readingTooFast(title: r.documentTitle, wpm: Int(wpm)))
            } else if wpm < config.minPlausibleWPM {
                pace = wpm / config.minPlausibleWPM
                flags.append(.readingIdle(title: r.documentTitle, wpm: Int(wpm)))
            }
        }

        // 2. Page flipping.
        let ppm = Double(r.pagesViewed) / r.activeMinutes
        if ppm > config.maxPagesPerMinute {
            pace *= config.maxPagesPerMinute / ppm
            flags.append(.pageFlipping(title: r.documentTitle, pagesPerMinute: (ppm * 10).rounded() / 10))
        }

        // 3. Relevance to the goal.
        let rel = relevance.relevance(of: r.documentTitle + " " + r.documentSnippet, to: goal)

        // 4. Scholarly verification.
        var trust = 1.0
        if !r.isVerifiedScholarly {
            trust = config.unverifiedDocumentFactor
            flags.append(.unverifiedDocument(title: r.documentTitle))
        }

        return (r.activeMinutes * pace * rel * trust, flags)
    }

    // MARK: - Helpers

    func saturate(_ minutes: Double, share: Double, target: Double) -> Double {
        let k = max(0.0001, share * target / 2)
        return 1 - exp(-max(0, minutes) / k)
    }

    func penalty(forDetourMinutes minutes: Double) -> Double {
        let maxPenalty: Double
        switch config.penaltyMode {
        case .progressOnly: return 0
        case .gentle: maxPenalty = config.gentleMaxPenalty
        case .strict: maxPenalty = config.strictMaxPenalty
        }
        return maxPenalty * (1 - exp(-max(0, minutes) / max(1, config.detourPenaltyScaleMinutes)))
    }

    func insights(totals t: DayEvaluation.Totals, components c: DayEvaluation.Components, goal: Goal) -> [String] {
        var out: [String] = []
        if t.completedSessions > 0 {
            out.append("\(t.completedSessions) focus session\(t.completedSessions == 1 ? "" : "s") completed (\(Int(t.focusMinutes)) min).")
        }
        if t.creditedReadingMinutes >= 1 {
            out.append("\(Int(t.creditedReadingMinutes)) min of reading counted toward \"\(goal.title)\".")
        }
        if t.shieldsResisted > 0 {
            out.append("You turned back from a shield \(t.shieldsResisted)×.")
        }
        if t.detourMinutes >= 15 {
            let pct = Int((t.detourRatio * 100).rounded())
            out.append("Detours took \(Int(t.detourMinutes)) min (\(pct)% of tracked time). Tap your sticker to start a session.")
        }
        if out.isEmpty {
            out.append("No tracked activity yet. One short session is enough to get started.")
        }
        return out
    }
}
