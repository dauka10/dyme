import Foundation

/// Turns raw reader events (page shown, user interaction) into a `ReadingSession`.
///
/// This is the "PDF slit": inside our own reader we own the whole reading signal.
/// Active time only accrues while events keep arriving; gaps longer than
/// `idleTimeout` are treated as the user having walked away.
public struct ReadingTracker: Sendable {
    public let documentTitle: String
    public let documentSnippet: String
    public let isVerifiedScholarly: Bool
    public var idleTimeout: TimeInterval

    private(set) var activeSeconds: TimeInterval = 0
    private(set) var lastEvent: Date?
    private var pageWords: [Int: Int] = [:]

    public init(
        documentTitle: String,
        documentSnippet: String = "",
        isVerifiedScholarly: Bool = false,
        idleTimeout: TimeInterval = 90
    ) {
        self.documentTitle = documentTitle
        self.documentSnippet = documentSnippet
        self.isVerifiedScholarly = isVerifiedScholarly
        self.idleTimeout = idleTimeout
    }

    /// A page became visible. `wordCount` comes from PDFPage.string (0 for scanned pages).
    public mutating func pageShown(_ index: Int, wordCount: Int, at date: Date) {
        tick(date)
        pageWords[index] = wordCount
    }

    /// Scroll / zoom / highlight: proof the user is still there.
    public mutating func interaction(at date: Date) { tick(date) }

    /// App went to background or the reader closed.
    public mutating func pause(at date: Date) {
        tick(date)
        lastEvent = nil
    }

    public func session() -> ReadingSession {
        ReadingSession(
            documentTitle: documentTitle,
            documentSnippet: documentSnippet,
            isVerifiedScholarly: isVerifiedScholarly,
            pagesViewed: pageWords.count,
            activeSeconds: activeSeconds,
            estimatedWords: pageWords.values.reduce(0, +)
        )
    }

    private mutating func tick(_ date: Date) {
        if let last = lastEvent {
            let delta = date.timeIntervalSince(last)
            if delta > 0 { activeSeconds += min(delta, idleTimeout) }
        }
        lastEvent = date
    }

    /// Words in a PDF page string: whitespace-split count.
    public static func wordCount(_ text: String?) -> Int {
        guard let text else { return 0 }
        return text.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count
    }
}
