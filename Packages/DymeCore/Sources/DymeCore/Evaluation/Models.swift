import Foundation

/// What the user is working towards. Everything is scored relative to the active goal.
public struct Goal: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var title: String
    /// Free-text keywords used by the relevance scorer ("thesis", "transformer", "protein folding").
    public var keywords: [String]
    /// Minutes of aligned work per day that count as a "full" day.
    public var dailyTargetMinutes: Double
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        keywords: [String] = [],
        dailyTargetMinutes: Double = 120,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.keywords = keywords
        self.dailyTargetMinutes = dailyTargetMinutes
        self.createdAt = createdAt
    }
}

/// Calendar day key, `yyyy-MM-dd` in the user's current calendar/time zone.
public struct DayKey: Codable, Hashable, Comparable, Sendable, CustomStringConvertible {
    public let rawValue: String

    public init(_ date: Date, calendar: Calendar = .current) {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        rawValue = String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    public init?(rawValue: String) {
        let parts = rawValue.split(separator: "-")
        guard parts.count == 3, parts.allSatisfy({ Int($0) != nil }) else { return nil }
        self.rawValue = rawValue
    }

    public func date(calendar: Calendar = .current) -> Date? {
        let p = rawValue.split(separator: "-").compactMap { Int($0) }
        return calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }

    public static func < (l: DayKey, r: DayKey) -> Bool { l.rawValue < r.rawValue }
    public var description: String { rawValue }
}
