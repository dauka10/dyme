import XCTest
@testable import DymeCore

final class DayReviewTests: XCTestCase {
    let goal = Goal(title: "Finish thesis", keywords: ["thesis"], dailyTargetMinutes: 120)
    var cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Almaty")!; return c }()
    lazy var day = DayKey(t(9), calendar: cal)

    /// Today at hh:mm in Almaty.
    func t(_ h: Int, _ m: Int = 0) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: h, minute: m))!
    }

    func session(_ h: Int, _ minutes: Double, planned: Double? = nil) -> Signal {
        let p = planned ?? minutes
        return Signal(timestamp: t(h), kind: .focusSession(.init(
            start: t(h), end: t(h).addingTimeInterval(minutes * 60), plannedMinutes: p, completed: minutes >= p)))
    }

    func detour(_ h: Int, _ m: Int, _ minutes: Double) -> Signal {
        Signal(timestamp: t(h, m), kind: .detourUsage(minutes: minutes, source: .deviceActivityThreshold))
    }

    func review(_ signals: [Signal], now: Date? = nil) -> DayReview {
        DayReviewer().review(day: day, goal: goal, signals: signals, now: now ?? t(23), calendar: cal)
    }

    func testScoreMatchesEngineOnTenPointScale() {
        let signals = [session(9, 50), detour(14, 0, 15)]
        let engineScore = EvaluationEngine().evaluate(day: day, goal: goal, signals: signals).score
        XCTAssertEqual(review(signals).score, (engineScore / 10 * 10).rounded() / 10, accuracy: 0.051)
    }

    func testCloseDetourEventsMergeIntoOneBlunderAndRankWorstFirst() {
        let signals = [
            session(9, 25),
            detour(14, 0, 5), detour(14, 10, 10), detour(14, 30, 15),   // one 30-min block
            detour(20, 0, 5),                                           // a separate small one
        ]
        let r = review(signals)
        let detours = r.blunders.compactMap { b -> Double? in if case .detour(let m) = b.kind { return m }; return nil }
        XCTAssertEqual(detours, [30, 5], "merged and sorted by cost")
        XCTAssertGreaterThan(r.blunders[0].cost, r.blunders[1].cost)
        XCTAssertEqual(r.blunders[0].time, t(14))
    }

    func testBrokenSessionAndShieldOverrideAreBlunders() {
        let signals = [
            session(9, 10, planned: 50),
            Signal(timestamp: t(11), kind: .shieldEncounter(resisted: false)),
        ]
        let kinds = review(signals).blunders.map(\.kind)
        XCTAssertTrue(kinds.contains(.brokenSession(minutes: 10, planned: 50)))
        XCTAssertTrue(kinds.contains(.shieldOverride))
    }

    func testBestMoveUndoesTheWorstBlunder() throws {
        let r = review([session(9, 25), detour(15, 0, 60)])
        let best = try XCTUnwrap(r.bestMove)
        XCTAssertEqual(best.time, t(15))
        XCTAssertEqual(best.scoreBefore, r.score)
        XCTAssertEqual(best.gain, r.blunders[0].cost, accuracy: 0.001)
        XCTAssertGreaterThan(best.gain, 1, "an hour of detours instead of focus is a real blunder")
        XCTAssertEqual(r.blunders[0].severity, .blunder)
    }

    func testCleanDaySuggestsOneMoreSession() throws {
        let r = review([session(9, 50)])
        XCTAssertTrue(r.blunders.isEmpty)
        let best = try XCTUnwrap(r.bestMove)
        XCTAssertNil(best.time)
        XCTAssertGreaterThan(best.gain, 0)
    }

    func testTimelineIsHourlyAndNonDecreasingInProgressOnlyMode() {
        let r = review([session(9, 50), detour(12, 0, 30), session(15, 50)], now: t(16, 30))
        XCTAssertEqual(r.timeline.first?.time, t(10))
        XCTAssertEqual(r.timeline.last?.time, t(16, 30))
        XCTAssertEqual(r.timeline.count, 8) // 10,11,...,16, 16:30
        XCTAssertEqual(r.timeline.last?.score, r.score)
        for (a, b) in zip(r.timeline, r.timeline.dropFirst()) { XCTAssertLessThanOrEqual(a.score, b.score) }
    }

    func testEmptyDay() {
        let r = review([])
        XCTAssertEqual(r.score, 0)
        XCTAssertTrue(r.timeline.isEmpty)
        XCTAssertTrue(r.blunders.isEmpty)
    }
}
