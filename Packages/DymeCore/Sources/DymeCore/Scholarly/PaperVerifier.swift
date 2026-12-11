import Foundation

/// What we know about something the user wants to read.
public struct PaperQuery: Hashable, Sendable {
    public var url: URL?
    /// Shared text, or text extracted from the first pages of a PDF.
    public var text: String?
    /// Best-guess title (PDF metadata, page <title>, first line).
    public var title: String?

    public init(url: URL? = nil, text: String? = nil, title: String? = nil) {
        self.url = url
        self.text = text
        self.title = title
    }

    public var identifiers: [PaperIdentifier] {
        var ids: [PaperIdentifier] = []
        if let url { ids += PaperIdentifier.extract(from: url) }
        if let text { ids += PaperIdentifier.extract(from: text) }
        var seen = Set<PaperIdentifier>()
        return ids.filter { seen.insert($0).inserted }
    }
}

/// Resolves a `PaperQuery` to verified metadata.
///
/// Order, cheapest first:
///   1. cache
///   2. OpenAlex singleton lookup for each identifier ($0)
///   3. If OpenAlex failed *or* doesn't have it yet (indexing lags by days):
///      Crossref for DOIs, the arXiv API for arXiv IDs
///   4. OpenAlex title search ($0.001), accepted only if title similarity ≥ `titleThreshold`
public actor PaperVerifier {
    public let openAlex: OpenAlexClient
    public let crossref: CrossrefClient
    public let arxiv: ArxivClient
    public let cache: VerificationCache
    public var titleThreshold: Double
    public var allowTitleSearch: Bool

    public init(openAlex: OpenAlexClient = OpenAlexClient(), crossref: CrossrefClient = CrossrefClient(),
                arxiv: ArxivClient = ArxivClient(), cache: VerificationCache = VerificationCache(), titleThreshold: Double = 0.85,
                allowTitleSearch: Bool = true) {
        self.openAlex = openAlex
        self.crossref = crossref
        self.arxiv = arxiv
        self.cache = cache
        self.titleThreshold = titleThreshold
        self.allowTitleSearch = allowTitleSearch
    }

    public func verify(_ query: PaperQuery, useCache: Bool = true, now: Date = Date()) async -> VerificationResult {
        let ids = query.identifiers
        let titleKey = query.title.map(TitleMatcher.normalise).flatMap { $0.isEmpty ? nil : "title:\($0)" }
        let keys = ids.map(\.description) + [titleKey].compactMap { $0 }
        if useCache {
            for key in keys {
                if let hit = cache.get(key), hit.status != .unavailable { return hit }
            }
        }

        var sawUnavailable = false

        // 1–2. Identifier lookups.
        for id in ids {
            do {
                if let paper = try await openAlex.work(for: id) {
                    return remember(result(for: paper, id: id, similarity: nil, now: now), keys: keys)
                }
            } catch {
                sawUnavailable = true
            }
            // 3. Source-of-record fallback.
            do {
                if let paper = try await fallbackLookup(id) {
                    return remember(result(for: paper, id: id, similarity: nil, now: now), keys: keys)
                }
            } catch {
                sawUnavailable = true
            }
        }

        // 4. Title search.
        if allowTitleSearch, let title = query.title, TitleMatcher.normalise(title).split(separator: " ").count >= 3 {
            do {
                let candidates = try await openAlex.search(title: title)
                let best = candidates
                    .map { ($0, TitleMatcher.similarity(title, $0.title)) }
                    .max { $0.1 < $1.1 }
                if let (paper, sim) = best, sim >= titleThreshold {
                    return remember(result(for: paper, id: nil, similarity: sim, now: now), keys: keys)
                }
            } catch {
                sawUnavailable = true
            }
        }

        let miss = VerificationResult(status: sawUnavailable ? .unavailable : .notFound, checkedAt: now)
        return sawUnavailable ? miss : remember(miss, keys: keys)
    }

    private func fallbackLookup(_ id: PaperIdentifier) async throws -> PaperMetadata? {
        switch id {
        case .doi(let doi): try await crossref.work(doi: doi)
        case .arxiv(let a): try await arxiv.work(id: a)
        case .openAlex, .pmid: nil
        }
    }

    private func result(for paper: PaperMetadata, id: PaperIdentifier?, similarity: Double?, now: Date) -> VerificationResult {
        let status: VerificationResult.Status =
            paper.retractionNoticeFor != nil ? .retractionNotice
            : paper.isRetracted ? .retracted
            : (id != nil ? .verifiedByIdentifier : .verifiedByTitle)
        return VerificationResult(status: status, paper: paper, matchedIdentifier: id,
                                  titleSimilarity: similarity, checkedAt: now)
    }

    private func remember(_ r: VerificationResult, keys: [String]) -> VerificationResult {
        var allKeys = keys
        if let doi = r.paper?.doi { allKeys.append(PaperIdentifier.doi(doi).description) }
        for key in allKeys { cache.set(key, r) }
        return r
    }
}

/// Title similarity: Jaccard over normalised word sets, which is robust to subtitles, punctuation and case.
public enum TitleMatcher {
    public static func normalise(_ s: String) -> String {
        s.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    public static func similarity(_ a: String, _ b: String) -> Double {
        let x = Set(normalise(a).split(separator: " ")), y = Set(normalise(b).split(separator: " "))
        guard !x.isEmpty, !y.isEmpty else { return 0 }
        return Double(x.intersection(y).count) / Double(x.union(y).count)
    }
}

/// On-disk cache of verification results in the App Group, so the app and the share extension share it.
public final class VerificationCache: @unchecked Sendable {
    public let url: URL
    public var ttl: TimeInterval
    private let lock = NSLock()
    private var entries: [String: VerificationResult]

    public init(url: URL = AppGroup.containerURL.appendingPathComponent("verification-cache.json"),
                ttl: TimeInterval = 60 * 60 * 24 * 30) {
        self.url = url
        self.ttl = ttl
        entries = (try? Data(contentsOf: url)).flatMap { try? SignalLog.decoder.decode([String: VerificationResult].self, from: $0) } ?? [:]
    }

    public func get(_ key: String, now: Date = Date()) -> VerificationResult? {
        lock.lock(); defer { lock.unlock() }
        guard let e = entries[key], now.timeIntervalSince(e.checkedAt) < ttl else { return nil }
        return e
    }

    public func set(_ key: String, _ value: VerificationResult) {
        lock.lock(); defer { lock.unlock() }
        entries[key] = value
        if let data = try? SignalLog.encoder.encode(entries) { try? data.write(to: url, options: .atomic) }
    }
}
