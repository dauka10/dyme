import XCTest
@testable import DymeCore

/// Properties that must hold on every day, checked on thousands of generated days.
/// They need no labels, so they scale where hand-judged cases can't.
final class BehaviorInvariantTests: XCTestCase {
    let engine = BehaviorEngine()
    let days = BehaviorScenarioGenerator(seed: 7).days(5000)

    func testBoundedAndDeterministic() {
        for d in days {
            let a = engine.evaluate(d), b = engine.evaluate(d)
            XCTAssertEqual(a, b)
            XCTAssertLessThanOrEqual(abs(a.delta), engine.config.maxDelta)
        }
    }

    func testMoreScrollingNeverRaisesTheRating() {
        var failures: [String] = []
        for d in days {
            var more = d
            // Added just before the moment the day is judged: usage from the future isn't a valid day.
            let at = d.context.evaluatedAtHour == 24 ? 14 : max(0, d.context.evaluatedAtHour - 1)
            more.usage.append(AppUsage("TikTok", .shortVideo, at: at, 60))
            let before = engine.evaluate(d).delta, after = engine.evaluate(more).delta
            if after > before + 0.05 { failures.append("\(before) → \(after)\n\(d.narrative)") }
        }
        XCTAssertTrue(failures.isEmpty, "\(failures.count) days improved with extra TikTok. First:\n\(failures.first ?? "")")
    }

    func testMoreProgressNeverLowersTheRating() {
        var failures: [String] = []
        for d in days {
            var more = d
            // Only add progress to goals that are already measured: "no data" → "50%" is new information,
            // not more progress, and may fairly lower the rating.
            if d.context.screenTimeAvailable || d.context.focusSessionMinutes > 0 { more.context.focusSessionMinutes += 30 }
            if var h = more.health {
                h.activeCalories = h.activeCalories.map { $0 + 150 }
                h.steps = h.steps.map { $0 + 2000 }
                h.exerciseMinutes = h.exerciseMinutes.map { $0 + 15 }
                more.health = h
            }
            let before = engine.evaluate(d).delta, after = engine.evaluate(more).delta
            if after < before - 0.05 { failures.append("\(before) → \(after)\n\(d.narrative)") }
        }
        XCTAssertTrue(failures.isEmpty, "\(failures.count) days got worse with more progress. First:\n\(failures.first ?? "")")
    }

    func testSickDaysAndProgressOnlyModeNeverPenalise() {
        var cfg = BehaviorConfig(); cfg.penaltyScale = 0
        let progressOnly = BehaviorEngine(config: cfg)
        for d in days {
            XCTAssertGreaterThanOrEqual(progressOnly.evaluate(d).delta, 0)
            var sick = d; sick.context.kind = .sick
            XCTAssertGreaterThanOrEqual(engine.evaluate(sick).delta, 0)
        }
    }
}
