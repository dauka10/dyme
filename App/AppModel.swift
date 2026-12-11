import Foundation
import SwiftUI
import FamilyControls
import DymeCore

@MainActor
final class AppModel: ObservableObject {
    @Published var goal: Goal?
    @Published var today: DayEvaluation?
    @Published var history = ScoreHistory(days: [:])
    @Published var activeSession: FocusSessionController.Active?
    @Published var authorized = AuthorizationCenter.shared.authorizationStatus == .approved
    @Published var message: String?

    @Published var detourSelection = SelectionStore.load(.detour) {
        didSet { SelectionStore.save(detourSelection, as: .detour); restartMonitoring() }
    }
    @Published var alignedSelection = SelectionStore.load(.aligned) {
        didSet { SelectionStore.save(alignedSelection, as: .aligned); restartMonitoring() }
    }

    let system = EvaluationSystem()
    let controller: FocusSessionController
    let tags = TagRegistry(secret: TagSecret.loadOrCreate())
    private let nfc = NFCService()

    init() {
        controller = FocusSessionController(system: system)
        controller.applyShield = { ShieldManager.applyShield() }
        controller.removeShield = { ShieldManager.removeShield() }
        #if DEBUG
        DemoData.seedIfRequested(system: system)
        #endif
        goal = GoalStore.load()
        refresh()
    }

    // MARK: Permissions

    func requestAuthorization() async {
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
            authorized = true
            restartMonitoring()
        } catch {
            message = "Screen Time access is needed to shield apps: \(error.localizedDescription)"
        }
    }

    private func restartMonitoring() {
        guard authorized else { return }
        do { try ActivityMonitor.start() } catch { message = "Monitoring failed: \(error.localizedDescription)" }
    }

    // MARK: Goal

    func setGoal(title: String, keywords: String, minutes: Double) {
        var g = goal ?? Goal(title: title)
        g.title = title
        g.keywords = keywords.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        g.dailyTargetMinutes = minutes
        GoalStore.save(g)
        goal = g
        _ = try? system.reevaluate(day: DayKey(Date()), goal: g)
        refresh()
    }

    // MARK: NFC

    func scanSticker() {
        nfc.scan { [weak self] url in self?.handleTag(url: url) }
    }

    /// Entry point both for in-app scans and background tag reads (`onOpenURL`).
    func handleTag(url: URL?) {
        switch tags.evaluateScan(url: url) {
        case .accepted(let tagID):
            do {
                let wasActive = controller.active != nil
                try controller.toggle(tagID: tagID)
                message = wasActive ? "Session ended. Nice work." : "Focus on. Detours are shielded."
            } catch {
                message = "Couldn't save the session: \(error.localizedDescription)"
            }
        case .notPaired: message = "This sticker isn't paired with this phone."
        case .invalidSignature: message = "This sticker was paired on another device."
        case .notADymeTag: if url != nil { message = "That's not a Dyme sticker." }
        }
        refresh()
    }

    func pairNewSticker() {
        let payload = tags.mint()
        nfc.write(payload) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success: self.tags.pair(payload); self.message = "Sticker paired."
            case .failure(let e): self.message = "Pairing failed: \(e.localizedDescription)"
            }
        }
    }

    // MARK: Signals from the app itself

    func record(_ kind: Signal.Kind) {
        _ = try? system.record(Signal(kind: kind), goal: goal)
        refresh()
    }

    // MARK: Reading inbox (fed by the share extension)

    @Published var inbox: [InboxItem] = []
    private let readingInbox = ReadingInbox()

    func reloadInbox() { inbox = readingInbox.items() }

    func inboxFileURL(_ name: String) -> URL { readingInbox.fileURL(name) }

    func removeInboxItem(_ item: InboxItem) {
        try? readingInbox.remove(id: item.id)
        reloadInbox()
    }

    /// Copy a PDF from Files into the inbox, verify it, and return the stored item.
    func importPDF(_ url: URL) async -> InboxItem? {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        guard let name = try? readingInbox.importFile(at: url) else {
            message = "Couldn't import that PDF."
            return nil
        }
        let probe = PDFProbe(url: readingInbox.fileURL(name))
        let verification = await Scholarly.verifier.verify(probe?.query ?? PaperQuery())
        let item = InboxItem(title: probe?.title ?? url.deletingPathExtension().lastPathComponent,
                             localFileName: name, verification: verification)
        let saved = try? readingInbox.upsert(item)
        reloadInbox()
        return saved
    }

    /// Download the open-access PDF for an item that only has a URL (e.g. shared from arXiv).
    func downloadPDF(for item: InboxItem) async -> InboxItem? {
        guard let source = item.downloadablePDF else {
            message = "No open-access PDF found. Add the file from Files instead."
            return nil
        }
        do {
            let (data, _) = try await URLSession.shared.data(from: source)
            var updated = item
            updated.localFileName = try readingInbox.storePDF(data)
            let saved = try readingInbox.upsert(updated)
            reloadInbox()
            return saved
        } catch ReadingInbox.InboxError.notAPDF {
            message = "That link didn't return a PDF (it may be behind a paywall)."
        } catch {
            message = "Download failed: \(error.localizedDescription)"
        }
        return nil
    }

    func reverify(_ item: InboxItem) async {
        var query = PaperQuery(url: item.sourceURL, title: item.title)
        if let name = item.localFileName, let probe = PDFProbe(url: readingInbox.fileURL(name)) {
            query.text = probe.leadingText
            query.title = probe.title ?? item.title
        }
        var updated = item
        updated.verification = await Scholarly.verifier.verify(query, useCache: false)
        _ = try? readingInbox.upsert(updated)
        reloadInbox()
    }

    func refresh() {
        activeSession = controller.active
        if let goal { today = try? system.reevaluate(day: DayKey(Date()), goal: goal) }
        history = system.history()
    }
}
