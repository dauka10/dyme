import XCTest
@testable import DymeCore

final class FocusLiveStateTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    func testBuiltFromSessionUsesPlannedMinutes() {
        let s = FocusLiveState(session: .init(start: t0, plannedMinutes: 25, tagID: nil))
        XCTAssertEqual(s.plannedEnd.timeIntervalSince(t0), 25 * 60)
    }

    func testTaggedAndUntaggedSessionsLookTheSame() {
        let a = FocusLiveState(session: .init(start: t0, plannedMinutes: 25, tagID: nil), ratingChange: 3)
        let b = FocusLiveState(session: .init(start: t0, plannedMinutes: 25, tagID: "tag-1"), ratingChange: 3)
        XCTAssertEqual(a, b)
    }

    func testProgressIsClampedAndMonotonic() {
        let s = FocusLiveState(start: t0, plannedEnd: t0.addingTimeInterval(600))
        XCTAssertEqual(s.progress(at: t0.addingTimeInterval(-60)), 0)
        XCTAssertEqual(s.progress(at: t0.addingTimeInterval(300)), 0.5, accuracy: 1e-9)
        XCTAssertEqual(s.progress(at: t0.addingTimeInterval(9_999)), 1)
        var last = -1.0
        for sec in stride(from: 0.0, through: 700, by: 10) {
            let p = s.progress(at: t0.addingTimeInterval(sec))
            XCTAssertGreaterThanOrEqual(p, last); last = p
        }
    }

    func testZeroLengthPlanIsCompleteNotNaN() {
        let s = FocusLiveState(session: .init(start: t0, plannedMinutes: 0, tagID: nil))
        XCTAssertEqual(s.progress(at: t0), 1)
        XCTAssertTrue(s.isComplete(at: t0))
    }

    func testPlannedEndNeverBeforeStart() {
        let s = FocusLiveState(start: t0, plannedEnd: t0.addingTimeInterval(-100))
        XCTAssertEqual(s.plannedEnd, t0)
    }

    func testCompletion() {
        let s = FocusLiveState(start: t0, plannedEnd: t0.addingTimeInterval(60))
        XCTAssertFalse(s.isComplete(at: t0.addingTimeInterval(59)))
        XCTAssertTrue(s.isComplete(at: t0.addingTimeInterval(60)))
    }

    func testRatingChangeText() {
        func text(_ c: Double?) -> String? { FocusLiveState(start: t0, plannedEnd: t0, ratingChange: c).ratingChangeText }
        XCTAssertNil(text(nil))
        XCTAssertEqual(text(4.4), "+4")
        XCTAssertEqual(text(-3.2), "−3")
        XCTAssertEqual(text(0.3), "±0")
        XCTAssertEqual(text(-0.4), "±0")
    }

    func testRoundTripsThroughJSONSmall() throws {
        let s = FocusLiveState(start: t0, plannedEnd: t0.addingTimeInterval(1500), ratingChange: 2.5)
        let data = try JSONEncoder().encode(s)
        XCTAssertEqual(try JSONDecoder().decode(FocusLiveState.self, from: data), s)
        XCTAssertLessThan(data.count, 4096, "ActivityKit caps the dynamic payload at about 4 KB")
    }
}
