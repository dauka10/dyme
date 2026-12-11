import UIKit
import SwiftUI
import UniformTypeIdentifiers
import DymeCore

/// "Send to Dyme": accepts a PDF, a URL (arXiv, doi.org, publisher pages) or text with a DOI.
/// Verifies it against OpenAlex and saves it to the shared reading inbox.
final class ShareViewController: UIViewController {
    private let model = ShareModel()

    override func viewDidLoad() {
        super.viewDidLoad()
        model.finish = { [weak self] in self?.extensionContext?.completeRequest(returningItems: nil) }
        model.cancel = { [weak self] in
            self?.extensionContext?.cancelRequest(withError: NSError(domain: "Dyme", code: NSUserCancelledError))
        }
        let host = UIHostingController(rootView: ShareView(model: model))
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)

        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
        let sharedText = (extensionContext?.inputItems as? [NSExtensionItem])?
            .compactMap { $0.attributedContentText?.string }.joined(separator: "\n")
        Task { await model.load(providers: providers, extraText: sharedText) }
    }
}

@MainActor
final class ShareModel: ObservableObject {
    enum Phase { case loading, ready, saving, failed(String) }

    @Published var phase: Phase = .loading
    @Published var item: InboxItem?
    var finish: () -> Void = {}
    var cancel: () -> Void = {}

    private let inbox = ReadingInbox()

    func load(providers: [NSItemProvider], extraText: String?) async {
        var url: URL?
        var text = extraText ?? ""
        var localFile: String?
        var probe: PDFProbe?

        for p in providers {
            if p.hasItemConformingToTypeIdentifier(UTType.pdf.identifier), localFile == nil {
                if let (name, pr) = await copyPDF(from: p) { localFile = name; probe = pr }
            } else if p.hasItemConformingToTypeIdentifier(UTType.url.identifier), url == nil {
                let loaded = await loadURL(from: p)
                if loaded?.isFileURL == true, loaded?.pathExtension.lowercased() == "pdf", let loaded {
                    // Files app shares PDFs as file URLs.
                    if let name = try? inbox.importFile(at: loaded) {
                        localFile = name; probe = PDFProbe(url: inbox.fileURL(name))
                    }
                } else {
                    url = loaded
                }
            } else if p.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                text += "\n" + (await loadText(from: p) ?? "")
            }
        }

        if url == nil, let first = PaperIdentifier.extract(from: text).first, case .doi(let d) = first {
            url = URL(string: "https://doi.org/\(d)")
        }
        guard url != nil || localFile != nil || !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            phase = .failed("Nothing Dyme can read was shared.")
            return
        }

        let query = PaperQuery(
            url: url,
            text: [text, probe?.leadingText].compactMap { $0 }.joined(separator: "\n"),
            title: probe?.title
        )
        let verification = await Scholarly.verifier.verify(query)
        let fallbackTitle = probe?.title ?? url?.host() ?? String(text.prefix(80))
        item = InboxItem(title: fallbackTitle, sourceURL: url, localFileName: localFile, verification: verification)
        phase = .ready
    }

    func save() {
        guard let item else { return }
        phase = .saving
        do {
            try inbox.upsert(item)
            finish()
        } catch {
            phase = .failed("Couldn't save: \(error.localizedDescription)")
        }
    }

    // MARK: - NSItemProvider helpers

    private func copyPDF(from p: NSItemProvider) async -> (String, PDFProbe?)? {
        await withCheckedContinuation { cont in
            // The temp file is deleted when the handler returns, so copy inside it.
            _ = p.loadFileRepresentation(forTypeIdentifier: UTType.pdf.identifier) { tmp, _ in
                guard let tmp, let name = try? ReadingInbox().importFile(at: tmp) else { return cont.resume(returning: nil) }
                cont.resume(returning: (name, PDFProbe(url: ReadingInbox().fileURL(name))))
            }
        }
    }

    private func loadURL(from p: NSItemProvider) async -> URL? {
        await withCheckedContinuation { cont in
            p.loadItem(forTypeIdentifier: UTType.url.identifier) { obj, _ in
                cont.resume(returning: (obj as? URL) ?? (obj as? NSURL) as URL? ?? (obj as? String).flatMap(URL.init(string:)))
            }
        }
    }

    private func loadText(from p: NSItemProvider) async -> String? {
        await withCheckedContinuation { cont in
            p.loadItem(forTypeIdentifier: UTType.plainText.identifier) { obj, _ in
                cont.resume(returning: (obj as? String) ?? (obj as? NSString) as String?)
            }
        }
    }
}

struct ShareView: View {
    @ObservedObject var model: ShareModel

    var body: some View {
        NavigationStack {
            Group {
                switch model.phase {
                case .loading:
                    ProgressView("Checking the paper…")
                case .failed(let msg):
                    ContentUnavailableView(msg, systemImage: "exclamationmark.triangle")
                case .ready, .saving:
                    if let item = model.item { PaperCard(item: item) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle("Send to Dyme")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { model.cancel() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { model.save() }.disabled(model.item == nil)
                }
            }
        }
    }
}
