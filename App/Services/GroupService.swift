import Foundation
import CloudKit
import DymeCore

/// Where groups live. The only thing ever written about you is a `SharedDayResult` (score 0–10 and streak)
/// plus the display name you chose.
protocol GroupBackend: Sendable {
    func currentUserID() async throws -> String
    func create(_ group: FriendGroup) async throws
    func fetchGroup(code: String) async throws -> FriendGroup?
    func publish(_ result: SharedDayResult, name: String, memberID: String, in code: String) async throws
    func members(of code: String) async throws -> [GroupMember]
    func leave(code: String, memberID: String) async throws
}

/// CloudKit public database. Record types (create them in the CloudKit console, or let a development
/// build create them on first write):
/// - `DymeGroup`: recordName = invite code; `name` (String).
/// - `DymeMember`: recordName = "<code>_<userID>"; `group` (String, **Queryable**), `name`, `day` (String),
///   `score` (Double), `streak` (Int64).
/// Public-database records can only be changed by the user who created them, so nobody can edit your score.
struct CloudKitGroupBackend: GroupBackend {
    private let container: CKContainer
    private var db: CKDatabase { container.publicCloudDatabase }

    init() {
        let id = Bundle.main.object(forInfoDictionaryKey: "DymeCloudContainer") as? String
        container = id.flatMap { $0.isEmpty ? nil : CKContainer(identifier: $0) } ?? .default()
    }

    func currentUserID() async throws -> String {
        guard try await container.accountStatus() == .available else { throw GroupError.noICloud }
        return try await container.userRecordID().recordName
    }

    func create(_ group: FriendGroup) async throws {
        let record = CKRecord(recordType: "DymeGroup", recordID: CKRecord.ID(recordName: group.code))
        record["name"] = group.name
        _ = try await db.save(record)
    }

    func fetchGroup(code: String) async throws -> FriendGroup? {
        do {
            let r = try await db.record(for: CKRecord.ID(recordName: code))
            return FriendGroup(code: code, name: r["name"] as? String ?? "Group")
        } catch let e as CKError where e.code == .unknownItem {
            return nil
        }
    }

    func publish(_ result: SharedDayResult, name: String, memberID: String, in code: String) async throws {
        let id = CKRecord.ID(recordName: "\(code)_\(memberID)")
        let record: CKRecord
        do { record = try await db.record(for: id) } catch let e as CKError where e.code == .unknownItem {
            record = CKRecord(recordType: "DymeMember", recordID: id)
        }
        record["group"] = code
        record["name"] = name
        record["day"] = result.day.rawValue
        record["score"] = result.score
        record["streak"] = Int64(result.streak)
        _ = try await db.save(record)
    }

    func members(of code: String) async throws -> [GroupMember] {
        let query = CKQuery(recordType: "DymeMember", predicate: NSPredicate(format: "group == %@", code))
        let (matches, _) = try await db.records(matching: query, resultsLimit: 100)
        return matches.compactMap { id, result in
            guard let r = try? result.get() else { return nil }
            let memberID = String(id.recordName.dropFirst(code.count + 1))
            var shared: SharedDayResult?
            if let raw = r["day"] as? String, let day = DayKey(rawValue: raw), let score = r["score"] as? Double {
                shared = SharedDayResult(day: day, score: score, streak: Int(r["streak"] as? Int64 ?? 0))
            }
            return GroupMember(id: memberID, displayName: r["name"] as? String ?? "Friend", result: shared)
        }
    }

    func leave(code: String, memberID: String) async throws {
        _ = try? await db.deleteRecord(withID: CKRecord.ID(recordName: "\(code)_\(memberID)"))
    }
}

enum GroupError: LocalizedError {
    case noICloud, notFound
    var errorDescription: String? {
        switch self {
        case .noICloud: return "Sign in to iCloud in Settings to use groups."
        case .notFound: return "No group with that code."
        }
    }
}

#if DEBUG || DEMO_BUILD
/// Fake friends for `-demo YES` and the simulator.
actor DemoGroupBackend: GroupBackend {
    private var groups: [String: FriendGroup] = [:]
    private var rows: [String: [String: GroupMember]] = [:]

    init() {
        let g = FriendGroup(code: "STUDY7", name: "Thesis crew")
        groups[g.code] = g
        let today = DayKey(Date())
        rows[g.code] = Dictionary(uniqueKeysWithValues: [
            ("aru", "Aru", 7.8, 6), ("timur", "Timur", 5.4, 2), ("dana", "Dana", 8.6, 11), ("miras", "Miras", 3.1, 0),
        ].map { ($0.0, GroupMember(id: $0.0, displayName: $0.1, result: SharedDayResult(day: today, score: $0.2, streak: $0.3))) })
    }

    nonisolated func currentUserID() async throws -> String { "me" }
    func create(_ group: FriendGroup) async throws { groups[group.code] = group }
    func fetchGroup(code: String) async throws -> FriendGroup? { groups[code] }
    func publish(_ result: SharedDayResult, name: String, memberID: String, in code: String) async throws {
        rows[code, default: [:]][memberID] = GroupMember(id: memberID, displayName: name, result: result)
    }
    func members(of code: String) async throws -> [GroupMember] { Array(rows[code, default: [:]].values) }
    func leave(code: String, memberID: String) async throws { rows[code]?[memberID] = nil }
}
#endif
