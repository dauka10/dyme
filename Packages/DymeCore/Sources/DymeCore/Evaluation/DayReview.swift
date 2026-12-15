import Foundation

/// The paid "game review" of a day, like a chess engine's analysis of a game.
///
/// Every number comes from re-running the same pure `EvaluationEngine` on edited copies of the day's
/// signals ("what if this detour had been a focus session?"), so the review can never disagree with the score.
/// It runs on the device: Screen Time-derived signals never leave the phone.
public struct DayReview: Hashable, Sendable {
    public var day: DayKey
    /// The day's score on the 0–10 scale shown to users (engine score / 10).
    public var score: Double
    /// Score as the day went on, one point per hour that had activity up to `now`.
    public var timeline: [TimelinePoint]
    /// Moments that cost the most, worst first.
    public var blunders: [Blunder]
    /// The single change that would have raised the score the most.
    public var bestMove: BestMove?

    public struct TimelinePoint: Hashable, Sendable {
        public var time: Date
        public var score: Double
    }

    public struct Blunder: Hashable, Sendable, Identifiable {
        public enum Kind: Hashable, Sendable {
            /// Time in detour apps (merged when the threshold events are close together).
            case detour(minutes: Double)
            /// A focus session ended before its planned length.
            case brokenSession(minutes: Double, planned: Double)
            /// "I really need it" on the shield instead of going back to work.
            case shieldOverride
        }

        /// Chess-style annotation by cost on the 0–10 scale.
        public enum Severity: String, Hashable, Sendable {
            case blunder = "??"      // ≥ 1.0 point
            case mistake = "?"       // ≥ 0.4
            case inaccuracy = "?!"   // < 0.4
            init(cost: Double) {
                switch cost {
                case 1.0...: self = .blunder
                case 0.4..<1.0: self = .mistake
                default: self = .inaccuracy
                }
            }
        }

        public var id: Date { time }
        public var time: Date
        public var kind: Kind
        /// How much higher the day's score (0–10) would be with the better move instead.
        public var cost: Double
        public var severity: Severity { .init(cost: cost) }
        /// The better move, in words.
        public var alternative: String
    }

    public struct BestMove: Hashable, Sendable {
        public var time: Date?
        public var description: String
        public var scoreBefore: Double
        public var scoreAfter: Double
        public var gain: Double { scoreAfter - scoreBefore }
    }
}

public struct DayReviewer: Sendable {
    public var engine: EvaluationEngine
    /// Detour threshold events closer than this are one detour.
    public var mergeGap: TimeInterval = 30 * 60
    /// Length of the session suggested when there's no blunder to replace.
    public var suggestedSessionMinutes: Double = 25

    public init(engine: EvaluationEngine = EvaluationEngine()) { self.engine = engine }

    public func review(day: DayKey, goal: Goal, signals: [Signal], now: Date = Date(),
                       calendar: Calendar = .current) -> DayReview {
        let sorted = signals.sorted { $0.timestamp < $1.timestamp }
        let actual = score(sorted, day: day, goal: goal)

        // 1. Candidate blunders, each with the signals it replaces and its better alternative.
        var candidates: [Candidate] = []

        for block in detourBlocks(sorted) {
            let minutes = block.reduce(0) { $0 + $1.minutes }
            let start = block[0].signal.timestamp
            let session = Signal(timestamp: start, kind: .focusSession(.init(
                start: start, end: start.addingTimeInterval(minutes * 60), plannedMinutes: minutes, completed: true)))
            candidates.append(Candidate(time: start, kind: .detour(minutes: minutes),
                                        remove: Set(block.map { $0.signal.id }), add: session,
                                        text: "A \(Int(minutes))-min focus session instead"))
        }
        for s in sorted {
            switch s.kind {
            case .focusSession(let f) where !f.completed:
                var done = f
                done.end = f.start.addingTimeInterval(f.plannedMinutes * 60)
                done.completed = true
                candidates.append(Candidate(time: s.timestamp,
                                            kind: .brokenSession(minutes: f.minutes, planned: f.plannedMinutes),
                                            remove: [s.id], add: Signal(timestamp: s.timestamp, kind: .focusSession(done)),
                                            text: "Finish the planned \(Int(f.plannedMinutes)) min"))
            case .shieldEncounter(resisted: false):
                candidates.append(Candidate(time: s.timestamp, kind: .shieldOverride, remove: [s.id],
                                            add: Signal(timestamp: s.timestamp, kind: .shieldEncounter(resisted: true)),
                                            text: "Tap \"Back to work\" on the shield"))
            default: break
            }
        }

        var blunders: [DayReview.Blunder] = []
        for c in candidates {
            let edited: [Signal] = sorted.filter { !c.remove.contains($0.id) } + [c.add]
            let cost: Double = round1(max(0, score(edited, day: day, goal: goal) - actual))
            if cost > 0 {
                blunders.append(DayReview.Blunder(time: c.time, kind: c.kind, cost: cost, alternative: c.text))
            }
        }
        blunders.sort { (a: DayReview.Blunder, b: DayReview.Blunder) -> Bool in
            a.cost != b.cost ? a.cost > b.cost : a.time < b.time
        }

        // 2. Best move: undo the worst blunder, or (on a clean day) one more short session.
        let bestMove: DayReview.BestMove
        if let top = blunders.first {
            bestMove = .init(time: top.time, description: top.alternative,
                             scoreBefore: actual, scoreAfter: round1(actual + top.cost))
        } else {
            let t = min(now, calendar.date(byAdding: .day, value: 1, to: day.date(calendar: calendar) ?? now) ?? now)
            let extra = Signal(timestamp: t, kind: .focusSession(.init(
                start: t, end: t.addingTimeInterval(suggestedSessionMinutes * 60),
                plannedMinutes: suggestedSessionMinutes, completed: true)))
            let after = score(sorted + [extra], day: day, goal: goal)
            bestMove = .init(time: nil, description: "One more \(Int(suggestedSessionMinutes))-min focus session",
                             scoreBefore: actual, scoreAfter: after)
        }

        return DayReview(day: day, score: actual,
                         timeline: timeline(sorted, day: day, goal: goal, now: now, calendar: calendar),
                         blunders: blunders, bestMove: bestMove)
    }

    // MARK: - Helpers

    private struct Candidate {
        var time: Date
        var kind: DayReview.Blunder.Kind
        var remove: Set<UUID>
        var add: Signal
        var text: String
    }

    private func score(_ signals: [Signal], day: DayKey, goal: Goal) -> Double {
        round1(engine.evaluate(day: day, goal: goal, signals: signals).score / 10)
    }

    private func detourBlocks(_ sorted: [Signal]) -> [[(signal: Signal, minutes: Double)]] {
        var blocks: [[(signal: Signal, minutes: Double)]] = []
        for s in sorted {
            guard case .detourUsage(let minutes, _) = s.kind, minutes > 0 else { continue }
            if let last = blocks.last?.last, s.timestamp.timeIntervalSince(last.signal.timestamp) <= mergeGap {
                blocks[blocks.count - 1].append((s, minutes))
            } else {
                blocks.append([(s, minutes)])
            }
        }
        return blocks
    }

    private func timeline(_ sorted: [Signal], day: DayKey, goal: Goal, now: Date, calendar: Calendar) -> [DayReview.TimelinePoint] {
        guard let first = sorted.first?.timestamp, let dayStart = day.date(calendar: calendar),
              let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else { return [] }
        let end = min(now, dayEnd)
        // Hour boundaries from the first activity's hour to the current hour.
        var t = calendar.dateInterval(of: .hour, for: first)?.start ?? first
        var points: [DayReview.TimelinePoint] = []
        while t <= end {
            let next = min(end, t.addingTimeInterval(3600))
            let upTo = sorted.filter { $0.timestamp < next || ($0.timestamp == next && next == end) }
            points.append(.init(time: next, score: score(upTo, day: day, goal: goal)))
            if next == end { break }
            t = next
        }
        return points
    }

    private func round1(_ x: Double) -> Double { (x * 10).rounded() / 10 }
}
