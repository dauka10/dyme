import Foundation

/// How detours affect the score.
///
/// The research summary in docs/ suggests that negative feedback drives churn, so
/// `.progressOnly` is the default. The original product idea (penalise doomscrolling)
/// is kept as `.gentle` / `.strict` so it can be A/B tested.
public enum PenaltyMode: String, Codable, CaseIterable, Sendable {
    /// Detours never subtract points; they only show up as insights.
    case progressOnly
    /// Detours subtract up to `gentleMaxPenalty` points.
    case gentle
    /// Detours subtract up to `strictMaxPenalty` points.
    case strict
}

public struct EvaluationConfig: Codable, Hashable, Sendable {
    public var penaltyMode: PenaltyMode = .progressOnly

    // Component weights (renormalised if a component has no data, e.g. no shield encounters).
    public var focusWeight: Double = 0.35
    public var readingWeight: Double = 0.30
    public var alignmentWeight: Double = 0.20
    public var resistanceWeight: Double = 0.15

    /// Share of the goal's daily target each component needs to hit for ~86% of its credit.
    public var focusTargetShare: Double = 0.6
    public var readingTargetShare: Double = 0.4
    public var alignmentTargetShare: Double = 0.5

    /// Credit for minutes of a focus session that was broken early.
    public var brokenSessionCredit: Double = 0.5

    // Anti-gaming for the in-app reader.
    public var minPlausibleWPM: Double = 40     // below this: open but not really reading
    public var maxPlausibleWPM: Double = 600    // above this: skimming / page-flipping
    public var maxPagesPerMinute: Double = 3
    public var unverifiedDocumentFactor: Double = 0.7
    public var scannedDocumentPaceFactor: Double = 0.8 // no text layer → can't measure pace

    // Penalties (only used when penaltyMode != .progressOnly).
    public var gentleMaxPenalty: Double = 15
    public var strictMaxPenalty: Double = 40
    /// Detour minutes at which ~63% of the max penalty applies.
    public var detourPenaltyScaleMinutes: Double = 60

    /// Days at or above this score extend the streak.
    public var streakThreshold: Double = 35

    public init() {}

    public static let `default` = EvaluationConfig()
}
