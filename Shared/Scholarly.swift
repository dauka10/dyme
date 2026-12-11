import Foundation
import PDFKit
import DymeCore

/// App and share-extension wiring for paper verification.
enum Scholarly {
    /// From Info.plist `OpenAlexAPIKey` ← build setting `OPENALEX_API_KEY` ← Config/Secrets.xcconfig.
    static var apiKey: String? {
        let k = Bundle.main.object(forInfoDictionaryKey: "OpenAlexAPIKey") as? String
        return (k?.isEmpty == false && k != "your_key_here") ? k : nil
    }

    static let verifier = PaperVerifier(openAlex: OpenAlexClient(apiKey: apiKey))
}

/// Pulls what verification needs out of a local PDF: metadata title and the first pages' text,
/// which is where DOIs and arXiv margin stamps ("arXiv:2401.12345v2 [cs.LG]") usually appear.
struct PDFProbe {
    var title: String?
    var leadingText: String
    var pageCount: Int

    init?(url: URL, pages: Int = 2) {
        guard let doc = PDFDocument(url: url) else { return nil }
        pageCount = doc.pageCount
        let attrTitle = (doc.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        leadingText = (0..<min(pages, doc.pageCount)).compactMap { doc.page(at: $0)?.string }.joined(separator: "\n")
        // Many PDFs carry junk titles ("Microsoft Word - draft3.docx"). Fall back to the first substantial line.
        if let t = attrTitle, t.count > 8, !t.lowercased().contains("microsoft word"), !t.hasSuffix(".pdf") {
            title = t
        } else {
            title = leadingText.split(whereSeparator: \.isNewline)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .first { $0.count > 15 && $0.count < 250 && !$0.lowercased().hasPrefix("arxiv") }
        }
    }

    var query: PaperQuery { PaperQuery(text: leadingText, title: title) }
}
