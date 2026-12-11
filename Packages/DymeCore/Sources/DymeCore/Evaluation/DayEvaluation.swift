import Foundation

/// The result of evaluating one calendar day. Saved per day in the ScoreStore.
public struct DayEvaluation: Codable, Hashable, Sendable {
    public var day: DayKey
    public var goalID: UUID
    /// Final score, 0...100.
    public var score: Double
    public var grade: Grade
    public var components: Components
    public var totals: Totals
    public var penaltyApplied: Double
    public var flags: [Flag]
    public var insights: [String]
    public var evaluatedAt: Date

    /// Each component is 0...1; `resistance` is nil when there were no shield encounters.
    public struct Components: Codable, Hashable, Sendable {
        public var focus: Double
        public var reading: Double
        public var alignment: Double
        public var resistance: Double?
    }

    public struct Totals: Codable, Hashable, Sendable {
        public var focusMinutes: Double
        public var completedSessions: Int
        public var brokenSessions: Int
        public var readingMinutes: Double
        public var creditedReadingMinutes: Double
        public var alignedMinutes: Double
        public var detourMinutes: Double
        public var shieldsResisted: Int
        public var shieldsTotal: Int

        /// Share of tracked time that went to detours, 0...1.
        public var detourRatio: Double {
            let total = focusMinutes + readingMinutes + alignedMinutes + detourMinutes
            return total > 0 ? detourMinutes / total : 0
        }
    }

    public enum Grade: String, Codable, CaseIterable, Sendable {
        case deep, solid, steady, light, rest

        init(score: Double) {
            switch score {
            case 80...: self = .deep
            case 60..<80: self = .solid
            case 35..<60: self = .steady
            case 10..<35: self = .light
            default: self = .rest
            }
        }
    }

    /// Anti-gaming / data-quality flags. They reduce credit, never the user's dignity.
    public enum Flag: Codable, Hashable, Sendable {
        case readingTooFast(title: String, wpm: Int)
        case readingIdle(title: String, wpm: Int)
        case pageFlipping(title: String, pagesPerMinute: Double)
        case unverifiedDocument(title: String)
    }
}
