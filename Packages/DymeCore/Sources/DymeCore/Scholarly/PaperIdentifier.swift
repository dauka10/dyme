import Foundation

/// A persistent identifier for a scholarly work. All of these resolve via OpenAlex
/// *singleton* lookups, which cost $0 of the daily API budget.
public enum PaperIdentifier: Codable, Hashable, Sendable, CustomStringConvertible {
    case doi(String)        // normalised lowercase, no "https://doi.org/" prefix
    case arxiv(String)      // "2101.00001" or "hep-th/9901001", version stripped
    case openAlex(String)   // "W2741809807"
    case pmid(String)       // "12345678"

    public var description: String {
        switch self {
        case .doi(let v): "doi:\(v)"
        case .arxiv(let v): "arxiv:\(v)"
        case .openAlex(let v): "openalex:\(v)"
        case .pmid(let v): "pmid:\(v)"
        }
    }

    /// arXiv papers are registered with DataCite as 10.48550/arXiv.<id>, which OpenAlex indexes.
    public var doiEquivalent: String? {
        switch self {
        case .doi(let v): v
        case .arxiv(let v): "10.48550/arxiv.\(v)"
        default: nil
        }
    }

    // MARK: - Extraction

    /// All identifiers found in arbitrary text or a URL string, most specific first, de-duplicated.
    public static func extract(from text: String) -> [PaperIdentifier] {
        var out: [PaperIdentifier] = []
        func add(_ id: PaperIdentifier) { if !out.contains(id) { out.append(id) } }

        for m in matches(of: openAlexPattern, in: text) { add(.openAlex(m.uppercased())) }
        for m in matches(of: doiPattern, in: text) {
            let doi = normaliseDOI(m)
            // arXiv DOIs → keep as arXiv so the PDF URL can be derived.
            if doi.hasPrefix("10.48550/arxiv.") {
                add(.arxiv(stripVersion(String(doi.dropFirst("10.48550/arxiv.".count)))))
            } else {
                add(.doi(doi))
            }
        }
        for m in matches(of: arxivNewPattern, in: text) { add(.arxiv(stripVersion(m))) }
        for m in matches(of: arxivOldPattern, in: text) { add(.arxiv(stripVersion(m.lowercased()))) }
        for m in matches(of: pmidPattern, in: text) { add(.pmid(m)) }
        return out
    }

    public static func extract(from url: URL) -> [PaperIdentifier] {
        extract(from: url.absoluteString.removingPercentEncoding ?? url.absoluteString)
    }

    /// Direct PDF URL when derivable without a lookup.
    public var directPDFURL: URL? {
        if case .arxiv(let id) = self { return URL(string: "https://arxiv.org/pdf/\(id)") }
        return nil
    }

    // MARK: - Patterns

    // DOI: 10.<registrant>/<suffix>. The suffix stops at whitespace, quotes or angle brackets.
    static let doiPattern = #"10\.\d{4,9}/[^\s"'<>?#]+"#
    // New-style arXiv ids, only when anchored by "arxiv" context to avoid matching plain numbers.
    static let arxivNewPattern = #"(?i)(?<=arxiv[:./ ]|arxiv\.org/(?:abs|pdf)/)\d{4}\.\d{4,5}(?:v\d+)?"#
    static let arxivOldPattern = #"(?i)(?<=arxiv[: ]|arxiv\.org/(?:abs|pdf)/)[a-z\-]+(?:\.[a-z]{2})?/\d{7}(?:v\d+)?"#
    static let openAlexPattern = #"(?i)(?<=openalex\.org/(?:works/)?)W\d{5,}"#
    static let pmidPattern = #"(?i)(?<=pubmed\.ncbi\.nlm\.nih\.gov/|pmid[: ]{1,2})\d{5,9}"#

    static func matches(of pattern: String, in text: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = text as NSString
        return re.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range) }
    }

    static func normaliseDOI(_ raw: String) -> String {
        var d = raw.lowercased()
        // Trailing punctuation from prose ("see 10.1/abc.") and URL suffixes from publisher links.
        while let last = d.last, ".,;:)]}".contains(last) { d.removeLast() }
        for suffix in [".pdf", "/full", "/abstract", "/pdf"] where d.hasSuffix(suffix) {
            d.removeLast(suffix.count)
        }
        return d
    }

    static func stripVersion(_ id: String) -> String {
        id.replacingOccurrences(of: #"v\d+$"#, with: "", options: .regularExpression)
    }
}
