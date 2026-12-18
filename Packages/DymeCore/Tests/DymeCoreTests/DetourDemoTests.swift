import XCTest
@testable import DymeCore

final class DetourDemoTests: XCTestCase {
    private var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    private let goals: [BehaviorGoal] = [.activeCalories(500), .focusMinutes(120), .limit(.userDetour, 60),
                                         .sleep(bedtimeHour: 23, hours: 8)]

    private func at(_ hour: Double) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: 18))!.addingTimeInterval(hour * 3600)
    }

    /// The demo day so far: a morning session, some goal-app time, 50 minutes of detours.
    private func baseSignals() -> [Signal] {
        let m = at(9)
        return [
            Signal(timestamp: m.addingTimeInterval(3000), kind: .focusSession(.init(
                start: m, end: m.addingTimeInterval(3000), plannedMinutes: 50, completed: true, tagID: nil))),
            Signal(timestamp: at(10), kind: .alignedUsage(minutes: 30, source: .deviceActivityThreshold)),
            Signal(timestamp: at(11), kind: .detourUsage(minutes: 50, source: .deviceActivityThreshold)),
        ]
    }

    private func verdict(_ signals: [Signal], now: Date) -> BehaviorVerdict {
        let health = HealthSnapshot(activeCalories: 420, steps: 6000, exerciseMinutes: 25,
                                    stepsByHour: nil, wornHours: 12, sleep: nil)
        let day = BehaviorDayBuilder.build(day: DayKey(now, calendar: cal), goals: goals, signals: signals,
                                           health: health, kind: .normal, screenTimeAvailable: true,
                                           now: now, calendar: cal)
        return BehaviorEngine().evaluate(day)
    }

    private func outcome(_ app: DetourDemo.App) -> DetourDemo.Outcome {
        let now = at(16)
        let before = verdict(baseSignals(), now: now)
        let after = verdict(baseSignals() + [app.signal(minutes: DetourDemo.thresholdMinutes, at: now)], now: now)
        return DetourDemo.Outcome(before: before, after: after)
    }

    private func tempSystem() -> BehaviorSystem {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let suite = "dyme.test.\(UUID().uuidString)"
        let store = BehaviorStore(defaults: UserDefaults(suiteName: suite)!, url: dir.appendingPathComponent("behavior.json"))
        store.goals = goals
        let system = BehaviorSystem(log: SignalLog(directory: dir.appendingPathComponent("signals")), store: store, calendar: cal)
        baseSignals().forEach { try? system.log.append($0) }
        return system
    }

    func testRatingADemoHourSavesNothingAndRepeats() {
        let system = tempSystem()
        let health = HealthSnapshot(activeCalories: 420, steps: 6000, exerciseMinutes: 25,
                                    stepsByHour: nil, wornHours: 12, sleep: nil)
        let first = DetourDemo.rate(.instagram, system: system, health: health, now: at(16))
        let second = DetourDemo.rate(.instagram, system: system, health: health, now: at(16))
        XCTAssertEqual(first, second)
        XCTAssertLessThan(first.ratingChange, 0)
        XCTAssertEqual(system.signals(for: DayKey(at(16), calendar: cal)).count, baseSignals().count)
        XCTAssertNil(system.store.record(for: DayKey(at(16), calendar: cal)))
    }

    func testAGoalAppHourIsExplainedByAReward() {
        let system = tempSystem()
        let o = DetourDemo.rate(.linkedin, system: system, health: nil, now: at(16))
        let v = verdict(baseSignals() + [DetourDemo.App.linkedin.signal(minutes: 60, at: at(16))], now: at(16))
        let finding = v.findings.first { $0.message == o.headline }
        XCTAssertNotNil(finding, o.headline)
        XCTAssertGreaterThan(finding?.points ?? 0, 0, o.headline)
    }

    func testFifteenSecondsStandForOneHour() {
        XCTAssertEqual(DetourDemo.demoMinutes(afterRealSeconds: 15), 60, accuracy: 1e-9)
        XCTAssertEqual(DetourDemo.demoMinutes(afterRealSeconds: 7.5), 30, accuracy: 1e-9)
        XCTAssertEqual(DetourDemo.demoMinutes(afterRealSeconds: -3), 0)
        XCTAssertEqual(DetourDemo.demoMinutes(afterRealSeconds: DetourDemo.secondsPerDemoHour), DetourDemo.thresholdMinutes)
    }

    func testLiveStateEvaluatesFifteenSecondsAfterStart() {
        let s = DetourDemo.LiveState(app: .instagram, start: at(16))
        XCTAssertEqual(s.evaluateAt.timeIntervalSince(s.start), 15)
        XCTAssertNil(s.outcome)
    }

    func testSignalsMatchTheAppsRole() {
        guard case .detourUsage(let m, _) = DetourDemo.App.instagram.signal(minutes: 60, at: at(16)).kind else {
            return XCTFail("Instagram is a detour app")
        }
        XCTAssertEqual(m, 60)
        guard case .alignedUsage = DetourDemo.App.linkedin.signal(minutes: 60, at: at(16)).kind else {
            return XCTFail("LinkedIn is a goal app in the demo")
        }
    }

    func testAnHourOfInstagramLowersTodaysRating() {
        let o = outcome(.instagram)
        XCTAssertLessThan(o.ratingChange, 0, o.headline)
        XCTAssertFalse(o.headline.isEmpty)
    }

    func testTheSameHourInAGoalAppNeverLowersIt() {
        let o = outcome(.linkedin)
        XCTAssertGreaterThanOrEqual(o.ratingChange, 0, o.headline)
        XCTAssertGreaterThan(o.ratingChange, outcome(.instagram).ratingChange)
    }

    func testNoChangeHasAPlainHeadline() {
        let v = BehaviorVerdict(delta: 2, band: .neutral, rewards: 2, penalties: 0, findings: [])
        let o = DetourDemo.Outcome(before: v, after: v)
        XCTAssertEqual(o.ratingChangeText, "±0")
        XCTAssertEqual(o.headline, "No change: this hour didn't move today's rating.")
    }

    func testRatingChangeText() {
        XCTAssertEqual(DetourDemo.Outcome(ratingChange: -6.6, headline: "").ratingChangeText, "−7")
        XCTAssertEqual(DetourDemo.Outcome(ratingChange: 3.4, headline: "").ratingChangeText, "+3")
    }
}
