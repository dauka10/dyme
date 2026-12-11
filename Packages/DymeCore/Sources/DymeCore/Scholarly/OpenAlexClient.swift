import Foundation

/// OpenAlex works API (https://help.openalex.org).
///
/// Budget notes (checked 2026-12-11):
/// - Singleton lookups (`/works/doi:…`, `/works/W…`, `/works/pmid:…`) cost **$0**. Use them first.
/// - `search` costs $0.001 and `list` $0.0001 against a $1/day free-key budget, which is 10× the keyless one.
/// - Keyless traffic is limited per IP (10 req/s); a free key gives 30 req/s.
/// - "One app, one key": one embedded key is shared by every install. Plan a proxy before scaling.
public struct OpenAlexClient: Sendable {
    public var http: any HTTPClient
    public var apiKey: String?
    public var baseURL = URL(string: "https://api.openalex.org")!

    static let fields = [
        "id", "doi", "display_name", "publication_year", "abstract_inverted_index", "primary_location",
        "authorships", "cited_by_count", "is_retracted", "type", "best_oa_location",
    ].joined(separator: ",")

    public init(http: any HTTPClient = URLSessionHTTPClient(), apiKey: String? = nil) {
        self.http = http
        self.apiKey = apiKey?.isEmpty == true ? nil : apiKey
    }

    /// Free singleton lookup. Returns nil on 404.
    public func work(for id: PaperIdentifier) async throws -> PaperMetadata? {
        let path: String
        switch id {
        case .openAlex(let w): path = w
        case .pmid(let p): path = "pmid:\(p)"
        case .doi, .arxiv: path = "doi:\(id.doiEquivalent!)"
        }
        guard var c = URLComponents(url: baseURL.appendingPathComponent("works"), resolvingAgainstBaseURL: false) else { return nil }
        // Keep the DOI's "/" intact. appendingPathComponent would percent-encode it.
        c.percentEncodedPath += "/" + (path.addingPercentEncoding(withAllowedCharacters: Self.pathAllowed) ?? path)
        c.queryItems = [URLQueryItem(name: "select", value: Self.fields)]
        guard let url = c.url else { return nil }

        let data = try await fetch(url)
        guard let data else { return nil }
        guard let raw = try? JSONDecoder().decode(RawWork.self, from: data) else { throw ScholarlyError.decoding }
        return raw.metadata
    }

    /// Paid ($0.001) title search. Returns up to `limit` candidates.
    public func search(title: String, limit: Int = 3) async throws -> [PaperMetadata] {
        var c = URLComponents(url: baseURL.appendingPathComponent("works"), resolvingAgainstBaseURL: false)!
        c.queryItems = [
            URLQueryItem(name: "search", value: title),
            URLQueryItem(name: "per_page", value: String(limit)),
            URLQueryItem(name: "select", value: Self.fields),
        ]
        guard let url = c.url, let data = try await fetch(url) else { return [] }
        guard let page = try? JSONDecoder().decode(RawPage.self, from: data) else { throw ScholarlyError.decoding }
        return page.results.compactMap(\.metadata)
    }

    // MARK: - Transport

    /// Data on 200, nil on 404, throws on everything else. Retries a per-second 429 once.
    private func fetch(_ url: URL, retry: Bool = true) async throws -> Data? {
        var headers: [String: String] = [:]
        if let apiKey { headers["Authorization"] = "Bearer \(apiKey)" }
        let (data, status, h) = try await http.get(url, headers: headers)
        switch status {
        case 200: return data
        case 404: return nil
        case 429:
            if let body = String(data: data, encoding: .utf8), body.contains("daily_budget") {
                throw ScholarlyError.dailyBudgetExhausted
            }
            let wait = h["retry-after"].flatMap(Double.init)
            if retry {
                try await Task.sleep(nanoseconds: UInt64(min(wait ?? 1, 3) * 1_000_000_000))
                return try await fetch(url, retry: false)
            }
            throw ScholarlyError.rateLimited(retryAfter: wait)
        default:
            throw ScholarlyError.http(status)
        }
    }

    static let pathAllowed: CharacterSet = {
        var s = CharacterSet.urlPathAllowed
        s.remove(charactersIn: "?#")
        return s
    }()

    // MARK: - Wire format

    struct RawPage: Decodable { let results: [RawWork] }

    struct RawWork: Decodable {
        let id: String?
        let doi: String?
        let display_name: String?
        let publication_year: Int?
        let abstract_inverted_index: [String: [Int]]?
        let primary_location: Location?
        let best_oa_location: Location?
        let authorships: [Authorship]?
        let cited_by_count: Int?
        let is_retracted: Bool?
        let type: String?

        struct Location: Decodable {
            let pdf_url: String?
            let source: Source?
            struct Source: Decodable { let display_name: String? }
        }
        struct Authorship: Decodable {
            let author: Author?
            struct Author: Decodable { let display_name: String? }
        }

        var metadata: PaperMetadata? {
            guard let title = display_name, !title.isEmpty else { return nil }
            return PaperMetadata(
                source: .openAlex,
                openAlexID: id.map { $0.replacingOccurrences(of: "https://openalex.org/", with: "") },
                doi: doi.map { $0.replacingOccurrences(of: "https://doi.org/", with: "").lowercased() },
                title: title,
                abstract: abstract_inverted_index.map(OpenAlexClient.reconstructAbstract),
                year: publication_year,
                venue: primary_location?.source?.display_name,
                authors: (authorships ?? []).compactMap { $0.author?.display_name },
                citedByCount: cited_by_count,
                type: type,
                isRetracted: is_retracted ?? false,
                openAccessPDF: (best_oa_location?.pdf_url ?? primary_location?.pdf_url).flatMap(URL.init(string:))
            )
        }
    }

    /// OpenAlex ships abstracts as {word: [positions]}; rebuild the text.
    static func reconstructAbstract(_ index: [String: [Int]]) -> String {
        var slots: [(Int, String)] = []
        for (word, positions) in index { for p in positions { slots.append((p, word)) } }
        return slots.sorted { $0.0 < $1.0 }.map(\.1).joined(separator: " ")
    }
}
