import Foundation

/// A single observation that feeds the evaluation engine.
///
/// Signals are produced by different "slits" (see docs/OPPORTUNITIES.md):
/// the app itself (NFC sessions, in-app reader), the DeviceActivityMonitor
/// extension (usage thresholds), and the ShieldAction extension (shield encounters).
/// They are appended to a shared App Group log and evaluated per day.
public struct Signal: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var timestamp: Date
    public var kind: Kind

    public init(id: UUID = UUID(), timestamp: Date = Date(), kind: Kind) {
        self.id = id
        self.timestamp = timestamp
        self.kind = kind
    }

    public enum Kind: Codable, Hashable, Sendable {
        /// An NFC-started focus session. `completed == false` means it was ended early.
        case focusSession(FocusSession)
        /// Time spent in apps/categories/domains the user marked as aligned with the goal.
        case alignedUsage(minutes: Double, source: UsageSource)
        /// Time spent in apps the user marked as detours (doomscroll candidates).
        case detourUsage(minutes: Double, source: UsageSource)
        /// A reading session from the in-app reader (PDF / arXiv / DOI).
        case reading(ReadingSession)
        /// The user hit a shield. `resisted == true` means they went back instead of asking to unlock.
        case shieldEncounter(resisted: Bool)
    }
}

public enum UsageSource: String, Codable, Hashable, Sendable {
    case deviceActivityThreshold   // DeviceActivityMonitor eventDidReachThreshold
    case webDomain                 // Safari web domain tokens
    case manual                    // user-entered
}

public struct FocusSession: Codable, Hashable, Sendable {
    public var start: Date
    public var end: Date
    public var plannedMinutes: Double
    public var completed: Bool
    /// Identifier of the paired NFC tag that started it (nil = started without a tag).
    public var tagID: String?

    public init(start: Date, end: Date, plannedMinutes: Double, completed: Bool, tagID: String? = nil) {
        self.start = start
        self.end = end
        self.plannedMinutes = plannedMinutes
        self.completed = completed
        self.tagID = tagID
    }

    public var minutes: Double { max(0, end.timeIntervalSince(start) / 60) }
}

public struct ReadingSession: Codable, Hashable, Sendable {
    public var documentTitle: String
    /// Abstract or first-page text used for relevance scoring (may be empty).
    public var documentSnippet: String
    /// Was the document resolved against a scholarly index (DOI / arXiv / Crossref / OpenAlex)?
    public var isVerifiedScholarly: Bool
    public var pagesViewed: Int
    /// Seconds the reader was foreground *and* the user interacted recently.
    public var activeSeconds: Double
    /// Rough word count of the pages viewed (PDFKit page string lengths / 5.5).
    public var estimatedWords: Int

    public init(
        documentTitle: String,
        documentSnippet: String = "",
        isVerifiedScholarly: Bool = false,
        pagesViewed: Int,
        activeSeconds: Double,
        estimatedWords: Int
    ) {
        self.documentTitle = documentTitle
        self.documentSnippet = documentSnippet
        self.isVerifiedScholarly = isVerifiedScholarly
        self.pagesViewed = pagesViewed
        self.activeSeconds = activeSeconds
        self.estimatedWords = estimatedWords
    }

    public var activeMinutes: Double { activeSeconds / 60 }
    public var wordsPerMinute: Double { activeMinutes > 0 ? Double(estimatedWords) / activeMinutes : 0 }
}
