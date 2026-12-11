import XCTest
@testable import DymeCore

final class EvaluationEngineTests: XCTestCase {
    let goal = Goal(title: "Finish thesis", keywords: ["transformer", "attention", "protein folding"], dailyTargetMinutes: 120)
    let day = DayKey(rawValue: "2026-12-11")!
    let t0 = Date(timeIntervalSince1970: 1_797_000_000)

    func session(_ minutes: Double, completed: Bool = true) -> Signal {
        .init(timestamp: t0, kind: .focusSession(.init(start: t0, end: t0.addingTimeInterval(minutes * 60),
                                                       plannedMinutes: minutes, completed: completed)))
    }

    func reading(title: String, minutes: Double, words: Int, pages: Int, verified: Bool = true) -> Signal {
        .init(timestamp: t0, kind: .reading(.init(documentTitle: title, isVerifiedScholarly: verified,
                                                  pagesViewed: pages, activeSeconds: minutes * 60, estimatedWords: words)))
    }

    func testEmptyDayScoresZeroWithFriendlyInsight() {
        let e = EvaluationEngine().evaluate(day: day, goal: goal, signals: [])
        XCTAssertEqual(e.score, 0)
        XCTAssertEqual(e.grade, .rest)
        XCTAssertNil(e.components.resistance)
        XCTAssertFalse(e.insights.isEmpty)
    }

    func testStrongDayIsDeep() {
        let signals = [
            session(50), session(50),
            reading(title: "Attention is all you need: transformer protein folding", minutes: 45, words: 9000, pages: 12),
            .init(timestamp: t0, kind: .alignedUsage(minutes: 60, source: .deviceActivityThreshold)),
            .init(timestamp: t0, kind: .shieldEncounter(resisted: true)),
            .init(timestamp: t0, kind: .shieldEncounter(resisted: true)),
        ]
        let e = EvaluationEngine().evaluate(day: day, goal: goal, signals: signals)
        XCTAssertGreaterThanOrEqual(e.score, 80, "\(e)")
        XCTAssertEqual(e.grade, .deep)
        XCTAssertEqual(e.totals.completedSessions, 2)
    }

    func testDiminishingReturns() {
        let engine = EvaluationEngine()
        let s1 = engine.evaluate(day: day, goal: goal, signals: [session(60)]).score
        let s2 = engine.evaluate(day: day, goal: goal, signals: [session(120)]).score
        let s3 = engine.evaluate(day: day, goal: goal, signals: [session(240)]).score
        XCTAssertLessThan(s1, s2)
        XCTAssertLessThan(s2 - s1 + 0.0001, s1, "second hour adds less than the first")
        XCTAssertLessThan(s3 - s2, s2 - s1)
    }

    func testBrokenSessionEarnsLessThanCompleted() {
        let engine = EvaluationEngine()
        let done = engine.evaluate(day: day, goal: goal, signals: [session(40)]).score
        let broken = engine.evaluate(day: day, goal: goal, signals: [session(40, completed: false)]).score
        XCTAssertLessThan(broken, done)
        XCTAssertGreaterThan(broken, 0)
    }

    // MARK: Penalty modes

    func testProgressOnlyNeverDeducts() {
        let signals = [session(50), .init(timestamp: t0, kind: .detourUsage(minutes: 180, source: .deviceActivityThreshold))]
        let withDetour = EvaluationEngine().evaluate(day: day, goal: goal, signals: signals)
        let without = EvaluationEngine().evaluate(day: day, goal: goal, signals: [session(50)])
        XCTAssertEqual(withDetour.score, without.score)
        XCTAssertEqual(withDetour.penaltyApplied, 0)
        XCTAssertTrue(withDetour.insights.contains { $0.contains("Detours") })
    }

    func testStrictPenalisesMoreThanGentle() {
        let signals = [session(50), .init(timestamp: t0, kind: .detourUsage(minutes: 90, source: .deviceActivityThreshold))]
        var c = EvaluationConfig(); c.penaltyMode = .gentle
        let gentle = EvaluationEngine(config: c).evaluate(day: day, goal: goal, signals: signals)
        c.penaltyMode = .strict
        let strict = EvaluationEngine(config: c).evaluate(day: day, goal: goal, signals: signals)
        XCTAssertGreaterThan(gentle.penaltyApplied, 0)
        XCTAssertLessThanOrEqual(gentle.penaltyApplied, c.gentleMaxPenalty)
        XCTAssertLessThan(strict.score, gentle.score)
        XCTAssertGreaterThanOrEqual(strict.score, 0)
    }

    // MARK: Anti-gaming

    func testPageFlippingIsDiscountedAndFlagged() {
        let engine = EvaluationEngine()
        let honest = engine.evaluate(day: day, goal: goal, signals: [reading(title: "transformer attention", minutes: 20, words: 4000, pages: 8)])
        let flipped = engine.evaluate(day: day, goal: goal, signals: [reading(title: "transformer attention", minutes: 20, words: 40000, pages: 200)])
        XCTAssertLessThan(flipped.totals.creditedReadingMinutes, honest.totals.creditedReadingMinutes)
        XCTAssertTrue(flipped.flags.contains { if case .pageFlipping = $0 { return true }; return false })
        XCTAssertTrue(flipped.flags.contains { if case .readingTooFast = $0 { return true }; return false })
    }

    func testIdleReaderIsDiscounted() {
        let e = EvaluationEngine().evaluate(day: day, goal: goal, signals: [reading(title: "transformer", minutes: 60, words: 300, pages: 1)])
        XCTAssertTrue(e.flags.contains { if case .readingIdle = $0 { return true }; return false })
        XCTAssertLessThan(e.totals.creditedReadingMinutes, 10)
    }

    func testIrrelevantAndUnverifiedReadingEarnsLess() {
        let engine = EvaluationEngine()
        let relevant = engine.evaluate(day: day, goal: goal, signals: [reading(title: "Transformer attention for protein folding", minutes: 30, words: 6000, pages: 8)])
        let offTopic = engine.evaluate(day: day, goal: goal, signals: [reading(title: "Celebrity gossip roundup", minutes: 30, words: 6000, pages: 8)])
        let unverified = engine.evaluate(day: day, goal: goal, signals: [reading(title: "Transformer attention for protein folding", minutes: 30, words: 6000, pages: 8, verified: false)])
        XCTAssertGreaterThan(relevant.score, offTopic.score)
        XCTAssertGreaterThan(relevant.score, unverified.score)
        XCTAssertGreaterThan(offTopic.score, 0, "reading still earns the relevance floor")
    }

    func testResistanceIsSmoothed() {
        let one = EvaluationEngine().evaluate(day: day, goal: goal, signals: [.init(timestamp: t0, kind: .shieldEncounter(resisted: false))])
        XCTAssertEqual(one.components.resistance!, 1.0 / 3.0, accuracy: 1e-9)
    }
}

final class RelevanceTests: XCTestCase {
    func testStemmingAndCoverage() {
        let s = KeywordRelevanceScorer()
        let g = Goal(title: "x", keywords: ["neural networks", "learning"])
        XCTAssertEqual(s.relevance(of: "A survey of neural network learning", to: g), 1, accuracy: 1e-9)
        XCTAssertEqual(s.relevance(of: "Cooking pasta", to: g), 0.25, accuracy: 1e-9)
    }

    func testFallsBackToGoalTitle() {
        let s = KeywordRelevanceScorer()
        let g = Goal(title: "Finish my thesis on photosynthesis")
        XCTAssertGreaterThan(s.relevance(of: "Photosynthesis in C4 plants", to: g), 0.25)
    }
}

final class ReadingTrackerTests: XCTestCase {
    func testIdleGapsAreCapped() {
        let t0 = Date(timeIntervalSince1970: 0)
        var r = ReadingTracker(documentTitle: "Paper", idleTimeout: 90)
        r.pageShown(0, wordCount: 500, at: t0)
        r.interaction(at: t0.addingTimeInterval(60))     // +60
        r.pageShown(1, wordCount: 400, at: t0.addingTimeInterval(120)) // +60
        r.interaction(at: t0.addingTimeInterval(3600))   // walked away: +90 only
        r.pause(at: t0.addingTimeInterval(3630))         // +30
        r.pageShown(1, wordCount: 400, at: t0.addingTimeInterval(9999)) // after pause: +0
        let s = r.session()
        XCTAssertEqual(s.activeSeconds, 240, accuracy: 1e-9)
        XCTAssertEqual(s.pagesViewed, 2)
        XCTAssertEqual(s.estimatedWords, 900)
    }

    func testWordCount() {
        XCTAssertEqual(ReadingTracker.wordCount("Hello  world\nfoo"), 3)
        XCTAssertEqual(ReadingTracker.wordCount(nil), 0)
    }
}
