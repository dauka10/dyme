import XCTest
@testable import DymeCore

final class SystemTests: XCTestCase {
    var dir: URL!
    var defaults: UserDefaults!
    var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    override func setUp() {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let suite = "dyme.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)!
    }

    override func tearDown() { try? FileManager.default.removeItem(at: dir) }

    func makeSystem() -> EvaluationSystem {
        EvaluationSystem(
            log: SignalLog(directory: dir.appendingPathComponent("signals"), calendar: calendar),
            store: ScoreStore(url: dir.appendingPathComponent("scores.json")),
            calendar: calendar
        )
    }

    func testRecordAppendsAndPersistsScore() throws {
        let system = makeSystem()
        let goal = Goal(title: "Thesis", dailyTargetMinutes: 60)
        let t0 = Date(timeIntervalSince1970: 1_797_000_000)
        try system.record(.init(timestamp: t0, kind: .alignedUsage(minutes: 30, source: .manual)), goal: goal)
        let e = try XCTUnwrap(system.record(.init(timestamp: t0, kind: .shieldEncounter(resisted: true)), goal: goal))

        XCTAssertEqual(system.log.signals(for: DayKey(t0, calendar: calendar)).count, 2)
        XCTAssertGreaterThan(e.score, 0)

        // Re-open the store from disk: the calendar entry survived.
        let reopened = ScoreStore(url: dir.appendingPathComponent("scores.json"))
        XCTAssertEqual(reopened.evaluation(for: DayKey(t0, calendar: calendar))?.score, e.score)
    }

    func testCorruptLinesAreSkipped() throws {
        let system = makeSystem()
        let t0 = Date(timeIntervalSince1970: 1_797_000_000)
        try system.log.append(.init(timestamp: t0, kind: .shieldEncounter(resisted: true)))
        let h = try FileHandle(forWritingTo: system.log.fileURL(for: DayKey(t0, calendar: calendar)))
        try h.seekToEnd(); try h.write(contentsOf: Data("{not json\n".utf8)); try h.close()
        try system.log.append(.init(timestamp: t0, kind: .shieldEncounter(resisted: false)))
        XCTAssertEqual(system.log.signals(for: DayKey(t0, calendar: calendar)).count, 2)
    }

    func testStreak() {
        let today = Date(timeIntervalSince1970: 1_797_000_000)
        func eval(_ offset: Int, _ score: Double) -> (DayKey, DayEvaluation) {
            let d = calendar.date(byAdding: .day, value: -offset, to: today)!
            let key = DayKey(d, calendar: calendar)
            var e = EvaluationEngine().evaluate(day: key, goal: Goal(title: "x"), signals: [])
            e.score = score
            return (key, e)
        }
        // today not yet qualifying, yesterday+2 days ago qualify, 3 days ago breaks.
        let days = Dictionary(uniqueKeysWithValues: [eval(0, 10), eval(1, 50), eval(2, 90), eval(3, 5), eval(4, 99)])
        let h = ScoreHistory(days: days, streakThreshold: 35)
        XCTAssertEqual(h.currentStreak(today: today, calendar: calendar), 2)
    }

    func testFocusControllerTogglesAndRecords() throws {
        let system = makeSystem()
        GoalStore.save(Goal(title: "Thesis", dailyTargetMinutes: 60), defaults)
        let controller = FocusSessionController(system: system, defaults: defaults)
        var shielded = false
        controller.applyShield = { shielded = true }
        controller.removeShield = { shielded = false }

        let t0 = Date(timeIntervalSince1970: 1_797_000_000)
        XCTAssertNil(try controller.toggle(tagID: "abc", plannedMinutes: 25, now: t0))
        XCTAssertTrue(shielded)
        XCTAssertNotNil(controller.active)

        let e = try controller.end(now: t0.addingTimeInterval(30 * 60))
        XCTAssertNotNil(e, "goal is read from the controller's defaults")
        XCTAssertFalse(shielded)
        XCTAssertNil(controller.active)
        let signals = system.log.signals(for: DayKey(t0, calendar: calendar))
        guard case .focusSession(let s)? = signals.first?.kind else { return XCTFail("no session") }
        XCTAssertTrue(s.completed)
        XCTAssertEqual(s.tagID, "abc")
    }
}

final class TagTests: XCTestCase {
    func testMintVerifyPair() {
        let defaults = UserDefaults(suiteName: "dyme.tags.\(UUID().uuidString)")!
        let reg = TagRegistry(secret: Data(repeating: 7, count: 32), defaults: defaults)
        let p = reg.mint()

        XCTAssertEqual(TagPayload(url: p.url), p, "URL round-trips")
        XCTAssertEqual(reg.evaluateScan(url: p.url), .notPaired)
        reg.pair(p)
        XCTAssertEqual(reg.evaluateScan(url: p.url), .accepted(tagID: p.tagID))

        let forged = TagPayload(tagID: p.tagID, signature: "AAAAAAAAAAAAAAAA")
        XCTAssertEqual(reg.evaluateScan(url: forged.url), .invalidSignature)

        let otherPhone = TagRegistry(secret: Data(repeating: 9, count: 32), defaults: defaults)
        XCTAssertEqual(otherPhone.evaluateScan(url: p.url), .invalidSignature)
        XCTAssertEqual(reg.evaluateScan(url: URL(string: "https://example.com")), .notADymeTag)

        reg.unpair(tagID: p.tagID)
        XCTAssertEqual(reg.evaluateScan(url: p.url), .notPaired)
    }
}
