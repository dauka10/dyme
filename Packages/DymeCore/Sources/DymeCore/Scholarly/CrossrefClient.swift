import Foundation

/// Crossref fallback for DOIs when OpenAlex is unavailable (budget or outage). No key needed.
public struct CrossrefClient: Sendable {
    public var http: any HTTPClient
    public var baseURL = URL(string: "https://api.crossref.org")!

    public init(http: any HTTPClient = URLSessionHTTPClient()) { self.http = http }

    public func work(doi: String) async throws -> PaperMetadata? {
        let encoded = doi.addingPercentEncoding(withAllowedCharacters: OpenAlexClient.pathAllowed) ?? doi
        guard let url = URL(string: baseURL.absoluteString + "/works/" + encoded) else { return nil }
        let (data, status, _) = try await http.get(url, headers: [:])
        switch status {
        case 200: break
        case 404: return nil
        case 429: throw ScholarlyError.rateLimited(retryAfter: nil)
        default: throw ScholarlyError.http(status)
        }
        guard let env = try? JSONDecoder().decode(Envelope.self, from: data) else { throw ScholarlyError.decoding }
        let m = env.message
        guard let title = m.title?.first, !title.isEmpty else { return nil }
        return PaperMetadata(
            source: .crossref,
            doi: m.DOI?.lowercased() ?? doi,
            title: title,
            abstract: m.abstract.map(Self.stripTags),
            year: m.issued?.dateParts?.first?.first ?? nil,
            venue: m.containerTitle?.first,
            authors: (m.author ?? []).map { [$0.given, $0.family].compactMap { $0 }.joined(separator: " ") },
            citedByCount: m.referencedByCount,
            type: m.type,
            isRetracted: Self.isRetracted(m),
            retractionNoticeFor: m.updateTo?.first(where: { Self.retractionTypes.contains($0.type ?? "") })?.DOI?.lowercased()
        )
    }

    /// Crossref (with the Retraction Watch data merged in since 2023) marks it in two places:
    /// - the retracted work carries `updated-by: [{type: "retraction", DOI: <notice>}]`
    /// - the retraction *notice* carries `update-to: [{type: "retraction", DOI: <original>}]`
    /// Publishers also prefix titles with "RETRACTED:", a fallback for records without the metadata.
    static let retractionTypes: Set<String> = ["retraction", "withdrawal", "removal"]

    static func isRetracted(_ m: Message) -> Bool {
        if (m.updatedBy ?? []).contains(where: { retractionTypes.contains($0.type ?? "") }) { return true }
        let t = (m.title?.first ?? "").uppercased()
        return t.hasPrefix("RETRACTED") || t.hasPrefix("WITHDRAWN")
    }

    /// Crossref abstracts are JATS XML ("<jats:p>…</jats:p>").
    static func stripTags(_ s: String) -> String {
        s.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    struct Envelope: Decodable { let message: Message }
    struct Message: Decodable {
        let DOI: String?
        let title: [String]?
        let abstract: String?
        let containerTitle: [String]?
        let author: [Author]?
        let issued: Issued?
        let referencedByCount: Int?
        let type: String?
        let updatedBy: [Update]?
        let updateTo: [Update]?

        enum CodingKeys: String, CodingKey {
            case DOI, title, abstract, author, issued, type
            case updatedBy = "updated-by"
            case updateTo = "update-to"
            case containerTitle = "container-title"
            case referencedByCount = "is-referenced-by-count"
        }
        struct Author: Decodable { let given: String?; let family: String? }
        struct Update: Decodable { let DOI: String?; let type: String? }
        struct Issued: Decodable {
            let dateParts: [[Int?]]?
            enum CodingKeys: String, CodingKey { case dateParts = "date-parts" }
        }
    }
}
