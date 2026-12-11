import XCTest
@testable import DymeCore

/// Canned HTTP: maps a URL substring to (status, body). Records every request.
final class StubHTTP: HTTPClient, @unchecked Sendable {
    var routes: [(match: String, status: Int, body: String)] = []
    private(set) var requests: [(url: URL, headers: [String: String])] = []
    private let lock = NSLock()

    func on(_ match: String, _ status: Int, _ body: String = "{}") { routes.append((match, status, body)) }

    func get(_ url: URL, headers: [String: String]) async throws -> (data: Data, status: Int, headers: [String: String]) {
        lock.withLock { requests.append((url, headers)) }
        let s = url.absoluteString
        guard let r = routes.first(where: { s.contains($0.match) }) else { return (Data(), 404, [:]) }
        return (Data(r.body.utf8), r.status, ["retry-after": "0"])
    }
}

let openAlexAttention = """
{
  "id": "https://openalex.org/W2963403868",
  "doi": "https://doi.org/10.48550/arXiv.1706.03762",
  "display_name": "Attention Is All You Need",
  "publication_year": 2017,
  "abstract_inverted_index": {"The": [0], "dominant": [1], "sequence": [2], "transduction": [3], "models": [4]},
  "primary_location": {"pdf_url": null, "source": {"display_name": "arXiv (Cornell University)"}},
  "best_oa_location": {"pdf_url": "https://arxiv.org/pdf/1706.03762", "source": null},
  "authorships": [{"author": {"display_name": "Ashish Vaswani"}}, {"author": {"display_name": "Noam Shazeer"}}],
  "cited_by_count": 100000,
  "is_retracted": false,
  "type": "preprint"
}
"""

final class PaperIdentifierTests: XCTestCase {
    func testExtractsDOIsFromProseAndURLs() {
        XCTAssertEqual(PaperIdentifier.extract(from: "See https://doi.org/10.1038/nature14539."), [.doi("10.1038/nature14539")])
        XCTAssertEqual(PaperIdentifier.extract(from: "https://www.nature.com/articles/10.1038/NATURE14539.pdf?x=1"),
                       [.doi("10.1038/nature14539")])
        XCTAssertEqual(PaperIdentifier.extract(from: "doi:10.1016/j.cell.2020.01.001, p. 3"), [.doi("10.1016/j.cell.2020.01.001")])
    }

    func testExtractsArxiv() {
        XCTAssertEqual(PaperIdentifier.extract(from: "https://arxiv.org/abs/1706.03762v7"), [.arxiv("1706.03762")])
        XCTAssertEqual(PaperIdentifier.extract(from: "arXiv:2401.12345v2 [cs.LG] 3 Jan 2024"), [.arxiv("2401.12345")])
        XCTAssertEqual(PaperIdentifier.extract(from: "https://arxiv.org/pdf/hep-th/9901001"), [.arxiv("hep-th/9901001")])
        XCTAssertEqual(PaperIdentifier.extract(from: "https://doi.org/10.48550/arXiv.1706.03762"), [.arxiv("1706.03762")])
        XCTAssertEqual(PaperIdentifier.arxiv("1706.03762").doiEquivalent, "10.48550/arxiv.1706.03762")
    }

    func testExtractsOpenAlexAndPMID() {
        XCTAssertEqual(PaperIdentifier.extract(from: "https://openalex.org/W2963403868"), [.openAlex("W2963403868")])
        XCTAssertEqual(PaperIdentifier.extract(from: "https://pubmed.ncbi.nlm.nih.gov/31234567/"), [.pmid("31234567")])
    }

    func testIgnoresPlainNumbers() {
        XCTAssertTrue(PaperIdentifier.extract(from: "Call 2024.12345 or visit example.com").isEmpty)
    }
}

final class OpenAlexClientTests: XCTestCase {
    func testSingletonLookupDecodesAndReconstructsAbstract() async throws {
        let http = StubHTTP()
        http.on("/works/doi:10.48550/arxiv.1706.03762", 200, openAlexAttention)
        let client = OpenAlexClient(http: http, apiKey: "k123")

        let fetched = try await client.work(for: .arxiv("1706.03762"))
        let paper = try XCTUnwrap(fetched)
        XCTAssertEqual(paper.title, "Attention Is All You Need")
        XCTAssertEqual(paper.openAlexID, "W2963403868")
        XCTAssertEqual(paper.doi, "10.48550/arxiv.1706.03762")
        XCTAssertEqual(paper.abstract, "The dominant sequence transduction models")
        XCTAssertEqual(paper.openAccessPDF?.absoluteString, "https://arxiv.org/pdf/1706.03762")
        XCTAssertEqual(paper.shortCitation, "Vaswani et al. · 2017 · arXiv (Cornell University)")

        let req = try XCTUnwrap(http.requests.first)
        XCTAssertEqual(req.headers["Authorization"], "Bearer k123")
        XCTAssertTrue(req.url.absoluteString.contains("select="), "keeps payloads small")
        XCTAssertFalse(req.url.absoluteString.contains("api_key"), "key goes in the header, not URL logs")
    }

    func testNoKeyMeansNoAuthHeader() async throws {
        let http = StubHTTP()
        http.on("/works/W1", 200, openAlexAttention)
        _ = try await OpenAlexClient(http: http, apiKey: "").work(for: .openAlex("W1"))
        XCTAssertNil(http.requests.first?.headers["Authorization"])
    }

    func test404IsNilAndBudgetIsTyped() async {
        let http = StubHTTP()
        http.on("doi:10.1/missing", 404)
        http.on("doi:10.1/broke", 429, #"{"reason":"daily_budget"}"#)
        let client = OpenAlexClient(http: http)
        let missing = try? await client.work(for: .doi("10.1/missing"))
        XCTAssertNil(missing ?? nil)
        do {
            _ = try await client.work(for: .doi("10.1/broke"))
            XCTFail("expected throw")
        } catch {
            XCTAssertEqual(error as? ScholarlyError, .dailyBudgetExhausted)
        }
    }
}

final class PaperVerifierTests: XCTestCase {
    var cacheURL: URL!

    override func setUp() {
        cacheURL = FileManager.default.temporaryDirectory.appendingPathComponent("vc-\(UUID().uuidString).json")
    }

    func makeVerifier(_ http: StubHTTP, search: Bool = true) -> PaperVerifier {
        PaperVerifier(openAlex: OpenAlexClient(http: http), crossref: CrossrefClient(http: http),
                      arxiv: ArxivClient(http: http), cache: VerificationCache(url: cacheURL), allowTitleSearch: search)
    }

    func testVerifiesByIdentifierAndCaches() async {
        let http = StubHTTP()
        http.on("/works/doi:10.48550/arxiv.1706.03762", 200, openAlexAttention)
        let v = makeVerifier(http)

        let r = await v.verify(PaperQuery(url: URL(string: "https://arxiv.org/abs/1706.03762")))
        XCTAssertEqual(r.status, .verifiedByIdentifier)
        XCTAssertTrue(r.countsAsScholarly)
        XCTAssertEqual(r.matchedIdentifier, .arxiv("1706.03762"))

        let again = await v.verify(PaperQuery(text: "arXiv:1706.03762v5"))
        XCTAssertEqual(again.status, .verifiedByIdentifier)
        XCTAssertEqual(http.requests.count, 1, "second lookup served from cache")
    }

    func testFallsBackToCrossrefWhenOpenAlexFails() async {
        let http = StubHTTP()
        http.on("api.openalex.org", 500)
        http.on("api.crossref.org/works/10.1038/nature14539", 200, """
        {"message": {"DOI": "10.1038/nature14539", "title": ["Deep learning"],
         "abstract": "<jats:p>Deep learning allows <jats:italic>computational</jats:italic> models</jats:p>",
         "container-title": ["Nature"], "author": [{"given": "Yann", "family": "LeCun"}],
         "issued": {"date-parts": [[2015, 5, 27]]}, "is-referenced-by-count": 70000, "type": "journal-article"}}
        """)
        let r = await makeVerifier(http).verify(PaperQuery(text: "doi 10.1038/nature14539"))
        XCTAssertEqual(r.status, .verifiedByIdentifier)
        XCTAssertEqual(r.paper?.source, .crossref)
        XCTAssertEqual(r.paper?.abstract, "Deep learning allows computational models")
        XCTAssertEqual(r.paper?.year, 2015)
    }

    func testTitleSearchRequiresHighSimilarity() async {
        let http = StubHTTP()
        http.on("search=", 200, "{\"results\": [\(openAlexAttention)]}")
        let v = makeVerifier(http)

        let good = await v.verify(PaperQuery(title: "Attention is all you need"))
        XCTAssertEqual(good.status, .verifiedByTitle)
        XCTAssertEqual(good.titleSimilarity ?? 0, 1, accuracy: 1e-9)

        let bad = await v.verify(PaperQuery(title: "Attention spans of goldfish in captivity"))
        XCTAssertEqual(bad.status, .notFound)
    }

    func testTitleSearchCanBeDisabledAndShortTitlesSkipped() async {
        let http = StubHTTP()
        http.on("search=", 200, "{\"results\": [\(openAlexAttention)]}")
        let off = await makeVerifier(http, search: false).verify(PaperQuery(title: "Attention is all you need"))
        XCTAssertEqual(off.status, .notFound)
        let short = await makeVerifier(http).verify(PaperQuery(title: "Notes"))
        XCTAssertEqual(short.status, .notFound)
        XCTAssertTrue(http.requests.isEmpty, "no paid search was made")
    }

    func testRetractedDoesNotCount() async {
        let http = StubHTTP()
        http.on("doi:10.1234/retracted", 200, openAlexAttention.replacingOccurrences(of: "\"is_retracted\": false", with: "\"is_retracted\": true"))
        let r = await makeVerifier(http).verify(PaperQuery(text: "10.1234/retracted"))
        XCTAssertEqual(r.status, .retracted)
        XCTAssertFalse(r.countsAsScholarly)
    }

    func testUnavailableIsNotCached() async {
        let http = StubHTTP()
        http.on("api.openalex.org", 503)
        let v = makeVerifier(http, search: false)
        let first = await v.verify(PaperQuery(text: "arXiv:1706.03762"))
        XCTAssertEqual(first.status, .unavailable)
        _ = await v.verify(PaperQuery(text: "arXiv:1706.03762"))
        // Each attempt: OpenAlex (503) + arXiv fallback (unrouted → 404 → nil). Nothing cached, so it repeats.
        XCTAssertEqual(http.requests.count, 4, "retries next time")
    }
}

final class ReadingInboxTests: XCTestCase {
    func testUpsertDeduplicatesSamePaperAndStoresPDF() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let inbox = ReadingInbox(root: root)
        let paper = PaperMetadata(source: .openAlex, openAlexID: "W1", doi: "10.1/x", title: "Paper")
        let verified = VerificationResult(status: .verifiedByIdentifier, paper: paper, matchedIdentifier: .doi("10.1/x"))

        let a = try inbox.upsert(InboxItem(title: "from Safari", sourceURL: URL(string: "https://doi.org/10.1/x"), verification: verified))
        let name = try inbox.storePDF(Data("%PDF-1.7 ...".utf8))
        let b = try inbox.upsert(InboxItem(title: "from Files", localFileName: name, verification: verified))

        let items = inbox.items()
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(b.id, a.id)
        XCTAssertEqual(items[0].localFileName, name)
        XCTAssertTrue(items[0].isVerified)
        XCTAssertThrowsError(try inbox.storePDF(Data("<html>".utf8)))

        try inbox.remove(id: a.id)
        XCTAssertTrue(inbox.items().isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: inbox.fileURL(name).path))
    }

    func testDownloadablePDFPrefersOpenAccess() {
        var item = InboxItem(title: "x", sourceURL: URL(string: "https://arxiv.org/abs/2401.12345"))
        XCTAssertEqual(item.downloadablePDF?.absoluteString, "https://arxiv.org/pdf/2401.12345")
        item.verification = VerificationResult(status: .verifiedByIdentifier, paper: PaperMetadata(
            source: .openAlex, title: "x", openAccessPDF: URL(string: "https://oa.example/x.pdf")))
        XCTAssertEqual(item.downloadablePDF?.absoluteString, "https://oa.example/x.pdf")
    }
}


// MARK: - Retractions (Crossref) and arXiv fallback

let crossrefWakefield = """
{"message": {"DOI": "10.1016/s0140-6736(97)11096-0", "type": "journal-article",
 "title": ["RETRACTED: Ileal-lymphoid-nodular hyperplasia, non-specific colitis, and pervasive developmental disorder in children"],
 "updated-by": [
   {"DOI": "10.1016/s0140-6736(04)15715-2", "type": "correction", "source": "retraction-watch"},
   {"DOI": "10.1016/s0140-6736(10)60175-4", "type": "retraction", "source": "retraction-watch"}]}}
"""

let crossrefNotice = """
{"message": {"DOI": "10.1016/s0140-6736(10)60175-4", "type": "journal-article",
 "title": ["Retraction\\u2014Ileal-lymphoid-nodular hyperplasia"],
 "update-to": [{"DOI": "10.1016/s0140-6736(97)11096-0", "type": "retraction", "source": "retraction-watch"}]}}
"""

let arxivAtom = """
<?xml version='1.0' encoding='UTF-8'?>
<feed xmlns:arxiv="http://arxiv.org/schemas/atom" xmlns="http://www.w3.org/2005/Atom">
  <id>https://arxiv.org/api/feed</id>
  <title>arXiv Query: id_list=2612.00001</title>
  <entry>
    <id>http://arxiv.org/abs/2612.00001v1</id>
    <title>Sparse   Attention
      for Protein Folding</title>
    <link href="https://arxiv.org/abs/2612.00001v1" rel="alternate" type="text/html"/>
    <link href="https://arxiv.org/pdf/2612.00001v1" rel="related" type="application/pdf" title="pdf"/>
    <summary>  We fold proteins with sparse transformers.  </summary>
    <published>2026-12-10T17:57:34Z</published>
    <arxiv:comment>12 pages</arxiv:comment>
    <author><name>Ada Lovelace</name></author>
    <author><name>Alan Turing</name></author>
  </entry>
</feed>
"""

final class RetractionAndArxivTests: XCTestCase {
    func makeVerifier(_ http: StubHTTP) -> PaperVerifier {
        PaperVerifier(openAlex: OpenAlexClient(http: http), crossref: CrossrefClient(http: http),
                      arxiv: ArxivClient(http: http),
                      cache: VerificationCache(url: FileManager.default.temporaryDirectory.appendingPathComponent("vc-\(UUID()).json")),
                      allowTitleSearch: false)
    }

    func testCrossrefUpdatedByRetractionIsRetracted() async throws {
        let http = StubHTTP()
        http.on("api.crossref.org/works/10.1016/s0140-6736(97)11096-0", 200, crossrefWakefield)
        let paper = try await CrossrefClient(http: http).work(doi: "10.1016/s0140-6736(97)11096-0")
        XCTAssertEqual(paper?.isRetracted, true)
        XCTAssertNil(paper?.retractionNoticeFor)

        // End to end: OpenAlex down → Crossref → retracted → does not count.
        http.on("api.openalex.org", 500)
        let r = await makeVerifier(http).verify(PaperQuery(text: "doi:10.1016/S0140-6736(97)11096-0"))
        XCTAssertEqual(r.status, .retracted)
        XCTAssertFalse(r.countsAsScholarly)
    }

    func testCrossrefCorrectionAloneIsNotRetraction() async throws {
        let http = StubHTTP()
        http.on("api.crossref.org", 200, """
        {"message": {"DOI": "10.1234/x", "title": ["A fine paper"],
         "updated-by": [{"DOI": "10.1234/fix", "type": "correction"}]}}
        """)
        let paper = try await CrossrefClient(http: http).work(doi: "10.1234/x")
        XCTAssertEqual(paper?.isRetracted, false)
    }

    func testCrossrefTitlePrefixFallback() async throws {
        let http = StubHTTP()
        http.on("api.crossref.org", 200, #"{"message": {"DOI": "10.1234/y", "title": ["WITHDRAWN: Something"]}}"#)
        let paper = try await CrossrefClient(http: http).work(doi: "10.1234/y")
        XCTAssertEqual(paper?.isRetracted, true)
    }

    func testRetractionNoticeIsItsOwnStatus() async {
        let http = StubHTTP()
        http.on("api.openalex.org", 404)
        http.on("api.crossref.org/works/10.1016/s0140-6736(10)60175-4", 200, crossrefNotice)
        let r = await makeVerifier(http).verify(PaperQuery(text: "10.1016/S0140-6736(10)60175-4"))
        XCTAssertEqual(r.status, .retractionNotice)
        XCTAssertEqual(r.paper?.retractionNoticeFor, "10.1016/s0140-6736(97)11096-0")
        XCTAssertFalse(r.countsAsScholarly)
    }

    func testArxivParsesAtom() async throws {
        let http = StubHTTP()
        http.on("export.arxiv.org/api/query", 200, arxivAtom)
        let fetched = try await ArxivClient(http: http).work(id: "2612.00001")
        let p = try XCTUnwrap(fetched)
        XCTAssertEqual(p.source, .arxiv)
        XCTAssertEqual(p.title, "Sparse Attention for Protein Folding", "whitespace collapsed; feed <title> ignored")
        XCTAssertEqual(p.abstract, "We fold proteins with sparse transformers.")
        XCTAssertEqual(p.authors, ["Ada Lovelace", "Alan Turing"])
        XCTAssertEqual(p.year, 2026)
        XCTAssertEqual(p.doi, "10.48550/arxiv.2612.00001")
        XCTAssertEqual(p.openAccessPDF?.absoluteString, "https://arxiv.org/pdf/2612.00001v1")
        XCTAssertFalse(p.isRetracted)
        XCTAssertTrue(http.requests[0].url.absoluteString.contains("id_list=2612.00001"))
    }

    func testFreshPreprintMissingFromOpenAlexVerifiesViaArxiv() async {
        let http = StubHTTP()
        http.on("api.openalex.org", 404)            // not indexed yet
        http.on("export.arxiv.org", 200, arxivAtom)
        let r = await makeVerifier(http).verify(PaperQuery(url: URL(string: "https://arxiv.org/abs/2612.00001v1")))
        XCTAssertEqual(r.status, .verifiedByIdentifier)
        XCTAssertEqual(r.paper?.source, .arxiv)
        XCTAssertTrue(r.countsAsScholarly)
    }

    func testWithdrawnArxivIsRetracted() async throws {
        let http = StubHTTP()
        http.on("export.arxiv.org", 200, arxivAtom.replacingOccurrences(of: "12 pages", with: "This paper has been withdrawn by the author"))
        let p = try await ArxivClient(http: http).work(id: "2612.00001")
        XCTAssertEqual(p?.isRetracted, true)
    }

    func testUnknownArxivIdIsNil() async throws {
        let http = StubHTTP()
        http.on("export.arxiv.org", 200, #"<?xml version="1.0"?><feed xmlns="http://www.w3.org/2005/Atom"><title>q</title></feed>"#)
        let none = try await ArxivClient(http: http).work(id: "9999.99999")
        XCTAssertNil(none)
        http.routes = []
        http.on("export.arxiv.org", 200, #"<feed xmlns="http://www.w3.org/2005/Atom"><entry><id>http://arxiv.org/api/errors#x</id><title>Error</title></entry></feed>"#)
        let err = try await ArxivClient(http: http).work(id: "bad")
        XCTAssertNil(err)
    }

    func testOldCacheEntriesStillDecode() throws {
        // A VerificationResult cached before `retractionNoticeFor` existed.
        let json = #"{"status":"verifiedByIdentifier","checkedAt":"2026-12-10T00:00:00Z","paper":{"source":"openAlex","title":"T","authors":[],"isRetracted":false}}"#
        let r = try SignalLog.decoder.decode(VerificationResult.self, from: Data(json.utf8))
        XCTAssertNil(r.paper?.retractionNoticeFor)
    }
}
