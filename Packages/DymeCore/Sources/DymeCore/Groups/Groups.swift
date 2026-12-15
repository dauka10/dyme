import Foundation

/// A group of friends who compare their daily evaluation.
///
/// Privacy rule: friends see **only** your day score (0–10) and streak. Never the components, minutes,
/// apps, reading titles, insights or goal. `SharedDayResult` is the single type that leaves the phone, and it
/// can only be built from those two numbers.
public struct FriendGroup: Codable, Hashable, Identifiable, Sendable {
    /// Short invite code, also the group's ID. Friends type it (or open a link) to join.
    public let code: String
    public var name: String
    public var id: String { code }

    public init(code: String = FriendGroup.makeCode(), name: String) {
        self.code = code
        self.name = name
    }

    /// 6 characters from an alphabet without look-alikes (no 0/O, 1/I/L).
    public static func makeCode() -> String {
        let alphabet = Array("ABCDEFGHJKMNPQRSTUVWXYZ23456789")
        return String((0..<6).map { _ in alphabet.randomElement()! })
    }

    public static func normalize(_ code: String) -> String {
        code.uppercased().filter { !$0.isWhitespace && $0 != "-" }
    }

    public static func isValid(_ code: String) -> Bool {
        let allowed = Set("ABCDEFGHJKMNPQRSTUVWXYZ23456789")
        return code.count == 6 && code.allSatisfy(allowed.contains)
    }
}

/// The only data a member publishes to a group.
public struct SharedDayResult: Codable, Hashable, Sendable {
    public let day: DayKey
    /// 0...10, one decimal.
    public let score: Double
    public let streak: Int

    public init(day: DayKey, score: Double, streak: Int) {
        self.day = day
        self.score = (min(max(score, 0), 10) * 10).rounded() / 10
        self.streak = max(0, streak)
    }

    /// Takes the evaluation's score and nothing else from it.
    public init(evaluation: DayEvaluation, streak: Int) {
        self.init(day: evaluation.day, score: evaluation.score / 10, streak: streak)
    }
}

/// One row on a group's board.
public struct GroupMember: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public var displayName: String
    public var result: SharedDayResult?
    public var isMe: Bool

    public init(id: String, displayName: String, result: SharedDayResult?, isMe: Bool = false) {
        self.id = id
        self.displayName = displayName
        self.result = result
        self.isMe = isMe
    }
}

public enum Leaderboard {
    public struct Row: Hashable, Identifiable, Sendable {
        public let member: GroupMember
        /// 1-based; members with equal scores share a rank. Nil when they haven't posted today.
        public let rank: Int?
        public var id: String { member.id }
    }

    /// Ranks members by today's score (only results for `day` count), ties by streak, then name.
    public static func rank(_ members: [GroupMember], day: DayKey) -> [Row] {
        func today(_ m: GroupMember) -> SharedDayResult? { m.result?.day == day ? m.result : nil }
        let sorted = members.sorted { a, b in
            switch (today(a), today(b)) {
            case let (x?, y?):
                if x.score != y.score { return x.score > y.score }
                if x.streak != y.streak { return x.streak > y.streak }
            case (_?, nil): return true
            case (nil, _?): return false
            case (nil, nil): break
            }
            return a.displayName.localizedCaseInsensitiveCompare(b.displayName) == .orderedAscending
        }
        var rows: [Row] = []
        var lastScore: Double?
        var lastRank = 0
        for (i, m) in sorted.enumerated() {
            guard let r = today(m) else { rows.append(Row(member: m, rank: nil)); continue }
            if r.score != lastScore { lastRank = i + 1; lastScore = r.score }
            rows.append(Row(member: m, rank: lastRank))
        }
        return rows
    }
}
