import Foundation

// Inputs and outputs of the BehaviorEngine: one day of cross-app evidence
// (Screen Time categories, HealthKit / Apple Watch, NFC focus sessions, sleep)
// judged against the goals the user set for that day.

/// What kind of app the time went to. Screen Time gives opaque tokens, so the category is the
/// one the user (or Apple's category token) assigned when they picked the app.
public enum AppCategory: String, Codable, CaseIterable, Sendable {
    // Detour-prone (infinite feeds, binge-able media)
    case shortVideo, socialFeed, video, streaming, games, news, shopping, dating, browser
    // Neutral / useful
    case messaging, productivity, education, reading, fitness, health, music, navigation, utility
    /// Apps the user picked as detours in Settings. On iPhone, Screen Time tokens are opaque, so the app
    /// only knows "your detour apps" and "your goal apps", not which app it was.
    case userDetour, userAligned

    /// How strongly untagged time here counts as a detour. 0 = never a detour.
    public var detourWeight: Double {
        switch self {
        case .shortVideo, .userDetour: 1.0
        case .socialFeed: 0.9
        case .games: 0.7
        case .streaming, .shopping, .dating: 0.6
        case .video, .news: 0.5      // long-form video / news can be learning; we can't tell
        case .browser: 0.3
        default: 0
        }
    }

    /// Words for people, used in finding messages and goal labels.
    public var displayName: String {
        switch self {
        case .shortVideo: "short video"
        case .socialFeed: "social feeds"
        case .video: "video"
        case .userDetour: "detour apps"
        case .userAligned: "goal apps"
        default: rawValue
        }
    }

    /// Share of minutes that count toward a focus goal. We can't see *what* was done in the app.
    public var focusCredit: Double {
        switch self {
        case .productivity, .education, .reading, .userAligned: 0.7
        default: 0
        }
    }

    /// How far to believe an "aligned with my goal" tag on this category. Tags on feed apps are
    /// the easiest loophole ("TikTok is research"), so they are trusted least.
    public var alignedTagTrust: Double {
        switch self {
        case .shortVideo: 0.2
        case .games: 0.3
        case .socialFeed: 0.5
        case .streaming: 0.6
        case .video, .browser, .news: 0.8
        default: 1
        }
    }
}

/// One stretch of app use. Hours are measured from the start of the day: 25.5 = 01:30 the next night.
public struct AppUsage: Codable, Hashable, Sendable {
    public var app: String
    public var category: AppCategory
    public var startHour: Double
    public var minutes: Double
    /// The user tagged this app as serving a goal (lecture videos, LinkedIn for a job search).
    public var aligned: Bool

    public init(_ app: String, _ category: AppCategory, at startHour: Double, _ minutes: Double, aligned: Bool = false) {
        self.app = app
        self.category = category
        self.startHour = startHour
        self.minutes = minutes
        self.aligned = aligned
    }

    public var endHour: Double { startHour + minutes / 60 }
}

public struct HealthSnapshot: Codable, Hashable, Sendable {
    public var activeCalories: Double?
    public var steps: Double?
    public var exerciseMinutes: Double?
    /// 24 values, steps in each clock hour. Lets the engine see "the watch did not move" during a scroll.
    public var stepsByHour: [Double]?
    /// Hours the watch was on the wrist. nil = no watch (phone-only estimates).
    public var wornHours: Double?
    /// The workout was typed in by hand, not measured.
    public var manualWorkout: Bool
    public var sleep: Sleep?

    public struct Sleep: Codable, Hashable, Sendable {
        /// 23.5 = 23:30, 25 = 01:00.
        public var bedtimeHour: Double
        public var hours: Double
        public init(bedtimeHour: Double, hours: Double) {
            self.bedtimeHour = bedtimeHour
            self.hours = hours
        }
    }

    public init(activeCalories: Double? = nil, steps: Double? = nil, exerciseMinutes: Double? = nil,
                stepsByHour: [Double]? = nil, wornHours: Double? = nil, manualWorkout: Bool = false, sleep: Sleep? = nil) {
        self.activeCalories = activeCalories
        self.steps = steps
        self.exerciseMinutes = exerciseMinutes
        self.stepsByHour = stepsByHour
        self.wornHours = wornHours
        self.manualWorkout = manualWorkout
        self.sleep = sleep
    }
}

public enum BehaviorGoal: Codable, Hashable, Sendable {
    case activeCalories(Double)
    case steps(Double)
    case exerciseMinutes(Double)
    /// Focus sessions plus credited time in productivity / education / reading apps.
    case focusMinutes(Double)
    /// Use an app category for at least N minutes ("Duolingo 20 min").
    case categoryMinutes(AppCategory, Double)
    /// Stay under N minutes in a category; nil = all detour time.
    case limit(AppCategory?, Double)
    case sleep(bedtimeHour: Double, hours: Double)

    public var label: String {
        switch self {
        case .activeCalories(let t): "burn \(Int(t)) active kcal"
        case .steps(let t): "\(Int(t)) steps"
        case .exerciseMinutes(let t): "\(Int(t)) min exercise"
        case .focusMinutes(let t): "\(Int(t)) min focus"
        case .categoryMinutes(let c, let t): "\(Int(t)) min of \(c.displayName)"
        case .limit(let c, let t): "under \(Int(t)) min of \(c?.displayName ?? "detours")"
        case .sleep(let b, let h): "bed by \(Self.clock(b)), sleep \(h.formatted())h"
        }
    }

    public static func clock(_ h: Double) -> String {
        let m = Int((h * 60).rounded()) % (24 * 60)
        return String(format: "%02d:%02d", m / 60, m % 60)
    }
}

public struct DayContext: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable { case normal, restDay, sick, travel }

    public var kind: Kind
    /// When the day is being judged. Before ~22:00 unmet goals still have time.
    public var evaluatedAtHour: Double
    /// Minutes in NFC-started focus sessions (the strongest focus evidence).
    public var focusSessionMinutes: Double
    public var pickups: Int?
    /// False when Screen Time data is missing (permission revoked, report extension failed).
    public var screenTimeAvailable: Bool

    public init(_ kind: Kind = .normal, at evaluatedAtHour: Double = 24, focus focusSessionMinutes: Double = 0,
                pickups: Int? = nil, screenTimeAvailable: Bool = true) {
        self.kind = kind
        self.evaluatedAtHour = evaluatedAtHour
        self.focusSessionMinutes = focusSessionMinutes
        self.pickups = pickups
        self.screenTimeAvailable = screenTimeAvailable
    }
}

public struct BehaviorDay: Codable, Hashable, Sendable {
    public var goals: [BehaviorGoal]
    public var usage: [AppUsage]
    public var health: HealthSnapshot?
    public var context: DayContext

    public init(goals: [BehaviorGoal], usage: [AppUsage] = [], health: HealthSnapshot? = nil, context: DayContext = .init()) {
        self.goals = goals
        self.usage = usage
        self.health = health
        self.context = context
    }
}

public struct BehaviorFinding: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case goalMet, goalProgress, limitKept
        case doomscroll, displacement, excessLeisure, limitExceeded, substitution
        case lateNight, sleepShort, fragmentation
        case unrealisticGoal, trivialGoal, insufficientData, dataAnomaly, distrustedTag
        case contextExempt, pending, movingWhileWatching, noGoals
    }

    public var kind: Kind
    /// Signed rating change this finding caused (0 for purely informational findings).
    public var points: Double
    public var message: String
}

public struct BehaviorVerdict: Codable, Hashable, Sendable {
    public enum Band: String, Codable, CaseIterable, Comparable, Sendable {
        case strongPenalty, penalty, neutral, reward, strongReward

        public init(delta: Double) {
            switch delta {
            case ..<(-12): self = .strongPenalty
            case ..<(-3): self = .penalty
            case ..<3: self = .neutral
            case ..<12: self = .reward
            default: self = .strongReward
            }
        }

        var order: Int { Self.allCases.firstIndex(of: self)! }
        public static func < (l: Band, r: Band) -> Bool { l.order < r.order }
    }

    /// Change to the user's running rating for this day.
    public var delta: Double
    public var band: Band
    public var rewards: Double
    public var penalties: Double
    public var findings: [BehaviorFinding]

    public var kinds: Set<BehaviorFinding.Kind> { Set(findings.map(\.kind)) }
}

/// A running, chess-style rating that daily verdicts move up and down.
public struct BehaviorRating: Codable, Hashable, Sendable {
    public var value: Double
    public init(value: Double = 1000) { self.value = value }

    public mutating func apply(_ verdict: BehaviorVerdict) {
        value = min(3000, max(0, value + verdict.delta))
    }
}
