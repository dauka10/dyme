import XCTest
@testable import DymeCore

final class BehaviorEngineTests: XCTestCase {
    let engine = BehaviorEngine()

    func testFoundingExampleIsAStrongPenaltyForDoomscrolling() {
        let still = (0..<24).map { (17...23).contains($0) ? 10.0 : 250 }
        let day = BehaviorDay(goals: [.activeCalories(2000)],
                              usage: [AppUsage("TikTok", .shortVideo, at: 18, 300)],
                              health: .init(activeCalories: 150, steps: 900, stepsByHour: still, wornHours: 15))
        let v = engine.evaluate(day)
        XCTAssertEqual(v.band, .strongPenalty, "\(v)")
        XCTAssertTrue(v.kinds.isSuperset(of: [.doomscroll, .unrealisticGoal]))
        var rating = BehaviorRating()
        rating.apply(v)
        XCTAssertLessThan(rating.value, 1000)
    }

    /// Guard rails that must hold whatever the tuning.
    func testMissingDataSicknessAndProgressOnlyNeverPenalise() {
        let tiktok = [AppUsage("TikTok", .shortVideo, at: 12, 300)]
        let noWatch = engine.evaluate(.init(goals: [.activeCalories(600)], usage: [AppUsage("TikTok", .shortVideo, at: 12, 100)],
                                            health: .init(activeCalories: 10, wornHours: 0)))
        XCTAssertGreaterThanOrEqual(noWatch.delta, 0)
        let sick = engine.evaluate(.init(goals: [.focusMinutes(120)], usage: tiktok, context: .init(.sick)))
        XCTAssertGreaterThanOrEqual(sick.delta, 0)
        var cfg = BehaviorConfig(); cfg.penaltyScale = 0
        for c in BehaviorCases.all {
            XCTAssertGreaterThanOrEqual(BehaviorEngine(config: cfg).evaluate(c.day).delta, 0, "case \(c.id)")
        }
    }

    func testMovingWhileWatchingIsNotDoomscrolling() {
        let walking = (0..<24).map { (17...18).contains($0) ? 4000.0 : 100 }
        let v = engine.evaluate(.init(goals: [.steps(10000)], usage: [AppUsage("TikTok", .shortVideo, at: 17, 120)],
                                      health: .init(steps: 6000, stepsByHour: walking)))
        XCTAssertFalse(v.kinds.contains(.doomscroll))
        XCTAssertTrue(v.kinds.contains(.movingWhileWatching))
    }

    func testPenaltiesWaitForTheEvening() {
        func at(_ h: Double) -> Double {
            engine.evaluate(.init(goals: [.activeCalories(600)], usage: [AppUsage("TikTok", .shortVideo, at: 9, 150)],
                                  health: .init(activeCalories: 100), context: .init(at: h))).delta
        }
        XCTAssertGreaterThan(at(12), at(18))
        XCTAssertGreaterThan(at(18), at(23))
    }

    /// The 100 hand-judged cases. Raise the floor as the engine improves; never lower it to make a change pass.
    func testCalibrationAgreement() {
        let results = BehaviorCalibration().run()
        XCTAssertEqual(results.count, 100)
        XCTAssertEqual(Set(results.map(\.testCase.id)).count, 100, "duplicate case ids")
        let agree = results.filter { $0.bandDistance == 0 }.count
        XCTAssertGreaterThanOrEqual(agree, 90, "engine agrees with the human judgment on \(agree)/100")
        let far = results.filter { $0.bandDistance >= 2 }.map(\.testCase.id)
        XCTAssertEqual(far, [], "cases where engine and judgment are two or more bands apart")
    }
}

final class BehaviorSystemTests: XCTestCase {
    func testAppSignalsBecomeABehaviorDayAndMoveTheRating() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let store = BehaviorStore(defaults: defaults, url: dir.appendingPathExtension("json"))
        store.goals = [.focusMinutes(120), .sleep(bedtimeHour: 23, hours: 8)]
        let system = BehaviorSystem(log: SignalLog(directory: dir, calendar: cal), store: store, calendar: cal)

        let day = DayKey(rawValue: "2026-12-10")!
        let start = day.date(calendar: cal)!
        func at(_ h: Double) -> Date { start.addingTimeInterval(h * 3600) }
        // 3 h of detours in the afternoon, then 90 min more at 01:00 the next night.
        try system.log.append(Signal(timestamp: at(17), kind: .detourUsage(minutes: 180, source: .deviceActivityThreshold)))
        try system.log.append(Signal(timestamp: at(26.5), kind: .detourUsage(minutes: 90, source: .deviceActivityThreshold)))
        // 04:00 on the day itself belongs to the previous night and must be ignored.
        try system.log.append(Signal(timestamp: at(4), kind: .detourUsage(minutes: 60, source: .deviceActivityThreshold)))

        let built = BehaviorDayBuilder.build(day: day, goals: store.goals, signals: system.signals(for: day), health: nil,
                                             kind: .normal, screenTimeAvailable: true, now: at(30), calendar: cal)
        XCTAssertEqual(built.usage.map(\.minutes), [180, 90])
        XCTAssertEqual(built.usage.last!.startHour, 25, accuracy: 0.01)

        let v = try system.evaluate(day: day, health: nil, now: at(30))
        XCTAssertTrue(v.kinds.contains(.lateNight), "\(v.findings)")
        XCTAssertTrue(v.kinds.contains(.doomscroll), "\(v.findings)")
        XCTAssertLessThan(store.rating.value, BehaviorStore.startingRating)

        store.setKind(.sick, for: day)
        XCTAssertGreaterThanOrEqual(try system.evaluate(day: day, health: nil, now: at(30)).delta, 0)
        XCTAssertGreaterThanOrEqual(store.rating.value, BehaviorStore.startingRating, "re-scoring a day replaces it")
    }
}
