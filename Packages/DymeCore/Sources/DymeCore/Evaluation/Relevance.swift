import Foundation

/// Scores how relevant a piece of text (document title + abstract) is to the goal, in 0...1.
///
/// The keyword scorer is the raw baseline. A later implementation can use Apple's
/// on-device Foundation Models / Core ML embeddings behind the same protocol.
public protocol RelevanceScorer: Sendable {
    func relevance(of text: String, to goal: Goal) -> Double
}

public struct KeywordRelevanceScorer: RelevanceScorer {
    /// Any reading earns at least this much relevance: reading is rarely worthless.
    public var floor: Double
    /// Number of distinct goal terms that must match for full relevance.
    public var termsForFullMatch: Int

    public init(floor: Double = 0.25, termsForFullMatch: Int = 3) {
        self.floor = floor
        self.termsForFullMatch = termsForFullMatch
    }

    public func relevance(of text: String, to goal: Goal) -> Double {
        var goalTerms = Set(goal.keywords.flatMap(Self.tokens))
        if goalTerms.isEmpty { goalTerms = Set(Self.tokens(goal.title)) }
        guard !goalTerms.isEmpty else { return 1 } // no goal terms → can't judge, don't punish

        let textTerms = Set(Self.tokens(text))
        let matched = goalTerms.intersection(textTerms).count
        let needed = max(1, min(termsForFullMatch, goalTerms.count))
        let coverage = min(1, Double(matched) / Double(needed))
        return floor + (1 - floor) * coverage
    }

    // MARK: - Tokenisation

    static let stopwords: Set<String> = [
        "the", "a", "an", "and", "or", "of", "to", "in", "on", "for", "with", "by", "is", "are",
        "my", "our", "at", "from", "as", "be", "this", "that", "it", "its", "into", "via", "using",
        "finish", "write", "do", "get", "study",
    ]

    static func tokens(_ s: String) -> [String] {
        s.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count > 2 && !stopwords.contains($0) }
            .map(stem)
    }

    /// Tiny suffix stripper: good enough to match "networks" ~ "network", "learning" ~ "learn".
    static func stem(_ w: String) -> String {
        for suffix in ["ations", "ation", "ings", "ing", "ies", "es", "ed", "s"] where w.count > suffix.count + 3 {
            if w.hasSuffix(suffix) { return String(w.dropLast(suffix.count)) }
        }
        return w
    }
}
