import SwiftUI
import PDFKit
import UniformTypeIdentifiers
import DymeCore

/// The "PDF slit": a reader we own end-to-end, so reading time, pace and relevance are measurable.
struct ReaderLibraryView: View {
    @State private var importing = false
    @State private var openURL: URL?

    var body: some View {
        List {
            Section {
                Button { importing = true } label: { Label("Open a PDF", systemImage: "doc.badge.plus") }
            } footer: {
                Text("Reading here counts toward your goal. Pace and relevance are checked on-device.")
            }
            // TODO: arXiv / DOI import, verified via OpenAlex or Crossref → isVerifiedScholarly = true.
        }
        .navigationTitle("Read")
        .fileImporter(isPresented: $importing, allowedContentTypes: [.pdf]) { result in
            openURL = try? result.get()
        }
        .fullScreenCover(item: $openURL) { url in ReaderView(url: url) }
    }
}

extension URL: @retroactive Identifiable { public var id: String { absoluteString } }

struct ReaderView: View {
    let url: URL
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) var dismiss
    @Environment(\.scenePhase) var phase
    @State private var tracker: ReadingTracker?

    var body: some View {
        NavigationStack {
            PDFKitView(url: url) { index, text in
                tracker?.pageShown(index, wordCount: ReadingTracker.wordCount(text), at: Date())
            } onInteraction: {
                tracker?.interaction(at: Date())
            }
            .ignoresSafeArea(edges: .bottom)
            .navigationTitle(url.deletingPathExtension().lastPathComponent)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { finish() } }
            }
        }
        .onAppear(perform: start)
        .onChange(of: phase) { _, p in if p != .active { tracker?.pause(at: Date()) } }
    }

    private func start() {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        let doc = PDFDocument(url: url)
        let title = (doc?.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String)
            ?? url.deletingPathExtension().lastPathComponent
        let snippet = String((doc?.page(at: 0)?.string ?? "").prefix(1500))
        tracker = ReadingTracker(documentTitle: title, documentSnippet: snippet, isVerifiedScholarly: false)
    }

    private func finish() {
        tracker?.pause(at: Date())
        if let session = tracker?.session(), session.activeSeconds > 0 {
            model.record(.reading(session))
        }
        dismiss()
    }
}

struct PDFKitView: UIViewRepresentable {
    let url: URL
    var onPage: (Int, String?) -> Void
    var onInteraction: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        let accessing = url.startAccessingSecurityScopedResource()
        view.document = PDFDocument(url: url)
        if accessing { url.stopAccessingSecurityScopedResource() }

        NotificationCenter.default.addObserver(
            context.coordinator, selector: #selector(Coordinator.pageChanged(_:)),
            name: .PDFViewPageChanged, object: view)
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.interacted))
        pan.cancelsTouchesInView = false
        pan.delegate = context.coordinator
        view.addGestureRecognizer(pan)
        context.coordinator.report(view)
        return view
    }

    func updateUIView(_ uiView: PDFView, context: Context) {}

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        let parent: PDFKitView
        init(_ p: PDFKitView) { parent = p }

        @objc func pageChanged(_ n: Notification) {
            if let v = n.object as? PDFView { report(v) }
        }

        @objc func interacted() { parent.onInteraction() }

        func report(_ v: PDFView) {
            guard let page = v.currentPage, let doc = v.document else { return }
            parent.onPage(doc.index(for: page), page.string)
        }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith o: UIGestureRecognizer) -> Bool { true }
    }
}
