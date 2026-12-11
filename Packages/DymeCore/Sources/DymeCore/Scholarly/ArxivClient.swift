import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

/// arXiv export API (Atom), the fallback for arXiv IDs.
///
/// Why it matters even though OpenAlex indexes arXiv: brand-new preprints can take days to show
/// up in OpenAlex, and users often share them the day they're posted. No key needed.
/// arXiv asks clients to space requests ~3 s apart; we make at most one call per verification.
public struct ArxivClient: Sendable {
    public var http: any HTTPClient
    public var baseURL = URL(string: "https://export.arxiv.org/api/query")!

    public init(http: any HTTPClient = URLSessionHTTPClient()) { self.http = http }

    public func work(id: String) async throws -> PaperMetadata? {
        var c = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)!
        c.queryItems = [URLQueryItem(name: "id_list", value: id), URLQueryItem(name: "max_results", value: "1")]
        let (data, status, _) = try await http.get(c.url!, headers: [:])
        switch status {
        case 200: break
        case 400, 404: return nil // malformed / unknown id
        case 429, 503: throw ScholarlyError.rateLimited(retryAfter: nil)
        default: throw ScholarlyError.http(status)
        }
        guard let entry = AtomParser.firstEntry(data) else { return nil }
        return entry.metadata(requestedID: id)
    }

    struct Entry {
        var id = "", title = "", summary = "", published = "", comment = "", journalRef = "", doi = ""
        var authors: [String] = []
        var pdf: String?

        func metadata(requestedID: String) -> PaperMetadata? {
            let clean = { (s: String) in
                s.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let t = clean(title)
            // The legacy API reports bad ids as an entry titled "Error".
            guard !t.isEmpty, t != "Error", id.contains("arxiv.org/abs/") else { return nil }
            let c = clean(comment).lowercased()
            return PaperMetadata(
                source: .arxiv,
                // Prefer the published-version DOI if the authors linked one; else arXiv's DataCite DOI.
                doi: doi.isEmpty ? "10.48550/arxiv.\(requestedID)" : clean(doi).lowercased(),
                title: t,
                abstract: clean(summary),
                year: Int(published.prefix(4)),
                venue: journalRef.isEmpty ? "arXiv" : clean(journalRef),
                authors: authors.map(clean),
                type: "preprint",
                // arXiv has no retraction metadata; withdrawn versions say so in the comment.
                isRetracted: c.contains("withdrawn") || c.contains("this paper has been withdrawn"),
                openAccessPDF: pdf.flatMap(URL.init(string:)) ?? URL(string: "https://arxiv.org/pdf/\(requestedID)")
            )
        }
    }

    /// Minimal Atom reader: only the first <entry>, only the fields we use.
    final class AtomParser: NSObject, XMLParserDelegate {
        private var entry: Entry?
        private var done = false
        private var inAuthor = false
        private var text = ""

        static func firstEntry(_ data: Data) -> Entry? {
            let delegate = AtomParser()
            let parser = XMLParser(data: data)
            parser.shouldProcessNamespaces = true
            parser.delegate = delegate
            parser.parse()
            return delegate.entry
        }

        func parser(_ p: XMLParser, didStartElement name: String, namespaceURI: String?,
                    qualifiedName: String?, attributes: [String: String] = [:]) {
            guard !done else { return }
            text = ""
            switch name {
            case "entry": entry = Entry()
            case "author": inAuthor = true
            case "link" where entry != nil && attributes["title"] == "pdf": entry?.pdf = attributes["href"]
            default: break
            }
        }

        func parser(_ p: XMLParser, foundCharacters s: String) { text += s }

        func parser(_ p: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            guard !done, entry != nil else { return }
            switch name {
            case "id": entry?.id = text
            case "title": entry?.title = text
            case "summary": entry?.summary = text
            case "published": entry?.published = text
            case "comment": entry?.comment = text
            case "journal_ref": entry?.journalRef = text
            case "doi": entry?.doi = text
            case "name" where inAuthor: entry?.authors.append(text)
            case "author": inAuthor = false
            case "entry": done = true; p.abortParsing()
            default: break
            }
        }
    }
}
