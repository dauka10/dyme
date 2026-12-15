import XCTest
@testable import DymeCore

final class QRLockTests: XCTestCase {
    var defaults: UserDefaults!
    let secret = Data(repeating: 7, count: 32)

    override func setUp() { defaults = UserDefaults(suiteName: "dyme.tests.\(UUID().uuidString)")! }

    func registry(_ secret: Data? = nil) -> QRLockRegistry {
        QRLockRegistry(secret: secret ?? self.secret, defaults: defaults)
    }

    func testPayloadRoundTripsThroughURL() {
        let p = QRPayload(lockID: "abc", action: .unblock, signature: "sig")
        XCTAssertEqual(p.url.absoluteString, "dyme://qr/v1/abc/unblock?s=sig")
        XCTAssertEqual(QRPayload(url: p.url), p)
        XCTAssertNil(QRPayload(url: URL(string: "dyme://tag/v1/abc?s=x")!))
        XCTAssertNil(QRPayload(url: URL(string: "dyme://qr/v1/abc/explode?s=x")!))
    }

    func testBlockAndUnblockCodesVerify() {
        let r = registry()
        let lock = r.create(name: "Social")
        for action in QRPayload.Action.allCases {
            XCTAssertEqual(r.evaluateScan(url: r.payload(for: lock, action: action).url),
                           .accepted(lockID: lock.id, action: action))
        }
    }

    func testBlockCodeCannotBeEditedIntoUnblock() {
        let r = registry()
        let lock = r.create(name: "Social")
        let block = r.payload(for: lock, action: .block)
        let forged = QRPayload(lockID: lock.id, action: .unblock, signature: block.signature)
        XCTAssertEqual(r.evaluateScan(url: forged.url), .invalidSignature)
    }

    func testCodeFromAnotherPhoneIsRejected() {
        let lock = registry().create(name: "Social")
        let other = registry(Data(repeating: 9, count: 32))
        XCTAssertEqual(registry().evaluateScan(url: other.payload(for: lock, action: .unblock).url), .invalidSignature)
    }

    func testDeletedLockIsUnknown() {
        let r = registry()
        let lock = r.create(name: "Games")
        let url = r.payload(for: lock, action: .block).url
        XCTAssertTrue(r.delete(id: lock.id))
        XCTAssertEqual(r.evaluateScan(url: url), .unknownLock)
        XCTAssertEqual(r.evaluateScan(url: URL(string: "https://example.com")!), .notADymeCode)
    }

    func testBlockingLockCannotBeDeleted() {
        let r = registry()
        var lock = r.create(name: "Games")
        lock.isBlocking = true
        r.update(lock)
        XCTAssertTrue(r.anyBlocking)
        XCTAssertFalse(r.delete(id: lock.id))
        XCTAssertEqual(r.locks.count, 1)
    }
}

final class GroupsTests: XCTestCase {
    let today = DayKey(rawValue: "2026-12-12")!
    let yesterday = DayKey(rawValue: "2026-12-11")!

    func testSharedResultClampsAndRounds() {
        XCTAssertEqual(SharedDayResult(day: today, score: 7.46, streak: 3).score, 7.5)
        XCTAssertEqual(SharedDayResult(day: today, score: 14, streak: -1).score, 10)
        XCTAssertEqual(SharedDayResult(day: today, score: 14, streak: -1).streak, 0)
    }

    func testSharedResultEncodesOnlyScoreAndStreak() throws {
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(
            SharedDayResult(day: today, score: 6.2, streak: 4))) as! [String: Any]
        XCTAssertEqual(Set(json.keys), ["day", "score", "streak"])
    }

    func testInviteCodes() {
        let code = FriendGroup.makeCode()
        XCTAssertTrue(FriendGroup.isValid(code))
        XCTAssertEqual(FriendGroup.normalize(" abc-23x "), "ABC23X")
        XCTAssertFalse(FriendGroup.isValid("ABC10O"))
    }

    func testLeaderboardRanksTodayAndSharesTies() {
        let members = [
            GroupMember(id: "a", displayName: "Ana", result: SharedDayResult(day: today, score: 6, streak: 1)),
            GroupMember(id: "b", displayName: "Bek", result: SharedDayResult(day: today, score: 8, streak: 2)),
            GroupMember(id: "c", displayName: "Cem", result: SharedDayResult(day: today, score: 6, streak: 5)),
            GroupMember(id: "d", displayName: "Dan", result: SharedDayResult(day: yesterday, score: 10, streak: 9)),
        ]
        let rows = Leaderboard.rank(members, day: today)
        XCTAssertEqual(rows.map(\.member.id), ["b", "c", "a", "d"])
        XCTAssertEqual(rows.map(\.rank), [1, 2, 2, nil])
    }
}
