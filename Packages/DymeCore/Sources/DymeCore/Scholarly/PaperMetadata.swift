import Foundation

/// Normalised metadata for a scholarly work, regardless of which index returned it.
public struct PaperMetadata: Codable, Hashable, Sendable {
    public enum Source: String, Codable, Sendable { case openAlex, crossref, arxiv }

    public var source: Source
    public var openAlexID: String?
    public var doi: String?
    public var title: String
    public var abstract: String?
    public var year: Int?
    public var venue: String?
    public var authors: [String]
    public var citedByCount: Int?
    public var type: String?
    public var isRetracted: Bool
    /// Set when this record *is* a retraction notice: the DOI of the work it retracts.
    public var retractionNoticeFor: String?
    /// Open-access PDF we may download into the reader.
    public var openAccessPDF: URL?

    public init(source: Source, openAlexID: String? = nil, doi: String? = nil, title: String,
                abstract: String? = nil, year: Int? = nil, venue: String? = nil, authors: [String] = [],
                citedByCount: Int? = nil, type: String? = nil, isRetracted: Bool = false,
                retractionNoticeFor: String? = nil, openAccessPDF: URL? = nil) {
        self.source = source
        self.openAlexID = openAlexID
        self.doi = doi
        self.title = title
        self.abstract = abstract
        self.year = year
        self.venue = venue
        self.authors = authors
        self.citedByCount = citedByCount
        self.type = type
        self.isRetracted = isRetracted
        self.retractionNoticeFor = retractionNoticeFor
        self.openAccessPDF = openAccessPDF
    }

    /// Text fed to the relevance scorer: title + abstract.
    public var relevanceText: String { [title, abstract].compactMap { $0 }.joined(separator: "\n") }

    public var shortCitation: String {
        let first = authors.first.map { $0.split(separator: " ").last.map(String.init) ?? $0 }
        let etal = authors.count > 1 ? " et al." : ""
        return [first.map { $0 + etal }, year.map(String.init), venue].compactMap { $0 }.joined(separator: " · ")
    }
}

/// Outcome of trying to verify that something the user reads is a real scholarly work.
public struct VerificationResult: Codable, Hashable, Sendable {
    public enum Status: String, Codable, Sendable {
        /// Resolved by a persistent identifier (DOI / arXiv / OpenAlex / PMID).
        case verifiedByIdentifier
        /// Resolved by title search with high similarity.
        case verifiedByTitle
        /// Found, but retracted or withdrawn. Treated as unverified for scoring.
        case retracted
        /// The document is a retraction notice, not research. Treated as unverified for scoring.
        case retractionNotice
        /// Looked up and not found.
        case notFound
        /// Network, budget or rate-limit problem. Retry later.
        case unavailable
    }

    public var status: Status
    public var paper: PaperMetadata?
    public var matchedIdentifier: PaperIdentifier?
    public var titleSimilarity: Double?
    public var checkedAt: Date

    public init(status: Status, paper: PaperMetadata? = nil, matchedIdentifier: PaperIdentifier? = nil,
                titleSimilarity: Double? = nil, checkedAt: Date = Date()) {
        self.status = status
        self.paper = paper
        self.matchedIdentifier = matchedIdentifier
        self.titleSimilarity = titleSimilarity
        self.checkedAt = checkedAt
    }

    /// What the evaluation engine uses for `ReadingSession.isVerifiedScholarly`.
    public var countsAsScholarly: Bool {
        status == .verifiedByIdentifier || status == .verifiedByTitle
    }
}
