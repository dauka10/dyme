import SwiftUI
import PDFKit
import UniformTypeIdentifiers
import DymeCore

/// The reading list (fed by the share extension and file import) and the PDF reader.
/// This is the "PDF slit": a reader we own end to end, so time, pace and relevance are measurable.
struct ReaderLibraryView: View {
    @EnvironmentObject var model: AppModel
    @State private var importing = false
    @State private var opening: InboxItem?
    @State private var busy: Set<UUID> = []

    var body: some View {
        List {
            Section {
                Button { importing = true } label: { Label("Open a PDF", systemImage: "doc.badge.plus") }
            } footer: {
                Text("Tip: use Share → Dyme from Safari, arXiv or Files. Verified papers count fully toward your goal.")
            }

            Section("Reading list") {
                if model.inbox.isEmpty {
                    Text("Nothing here yet.").foregroundStyle(.secondary)
                }
                ForEach(model.inbox) { item in
                    Button { open(item) } label: { InboxRow(item: item, busy: busy.contains(item.id)) }
                        .buttonStyle(.plain)
                        .swipeActions {
                            Button(role: .destructive) { model.removeInboxItem(item) } label: { Label("Delete", systemImage: "trash") }
                            if !item.isVerified {
                                Button { Task { await work(item) { await model.reverify(item) } } } label: {
                                    Label("Re-check", systemImage: "arrow.clockwise")
                                }.tint(.blue)
                            }
                        }
                }
            }
        }
        .navigationTitle("Read")
        .refreshable { model.reloadInbox() }
        .onAppear { model.reloadInbox() }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.pdf]) { result in
            guard let url = try? result.get() else { return }
            Task { if let item = await model.importPDF(url) { opening = item } }
        }
        .fullScreenCover(item: $opening) { item in
            if let name = item.localFileName {
                ReaderView(item: item, url: model.inboxFileURL(name))
            }
        }
    }

    private func open(_ item: InboxItem) {
        if item.localFileName != nil { opening = item; return }
        Task {
            await work(item) {
                if let updated = await model.downloadPDF(for: item) { opening = updated }
            }
        }
    }

    private func work(_ item: InboxItem, _ body: () async -> Void) async {
        busy.insert(item.id)
        await body()
        busy.remove(item.id)
    }
}

struct InboxRow: View {
    let item: InboxItem
    let busy: Bool

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.displayTitle).font(.body.weight(.medium)).lineLimit(2)
                if let cite = item.verification?.paper?.shortCitation, !cite.isEmpty {
                    Text(cite).font(.caption).foregroundStyle(.secondary)
                }
                VerificationBadge(result: item.verification)
            }
            Spacer()
            if busy { ProgressView() }
            else if item.localFileName == nil {
                Image(systemName: item.downloadablePDF == nil ? "doc" : "arrow.down.circle")
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(item.downloadablePDF == nil ? "No PDF" : "Download PDF")
            }
        }
        .contentShape(Rectangle())
    }
}

extension InboxItem {
    /// Text used for goal relevance: verified title + abstract beats raw PDF text.
    var relevanceSnippet: String? { verification?.paper?.relevanceText }
}

struct ReaderView: View {
    let item: InboxItem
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
            .navigationTitle(item.displayTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { finish() } }
                ToolbarItem(placement: .topBarLeading) {
                    Image(systemName: item.isVerified ? "checkmark.seal.fill" : "questionmark.circle")
                        .foregroundStyle(item.isVerified ? .green : .orange)
                        .accessibilityLabel(item.isVerified ? "Verified paper" : "Unverified document")
                }
            }
        }
        .onAppear(perform: start)
        .onChange(of: phase) { _, p in if p != .active { tracker?.pause(at: Date()) } }
    }

    private func start() {
        let snippet = item.relevanceSnippet ?? String((PDFProbe(url: url)?.leadingText ?? "").prefix(1500))
        tracker = ReadingTracker(documentTitle: item.displayTitle, documentSnippet: snippet,
                                 isVerifiedScholarly: item.isVerified)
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
        view.document = PDFDocument(url: url)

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
