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
    /// Always false in the TestFlight demo build, which has no Screen Time entitlement.
    @Published var authorized = !DemoBuild.isOn && AuthorizationCenter.shared.authorizationStatus == .approved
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
        controller = FocusActions.makeController(system: system)
        #if DEBUG || DEMO_BUILD
        DemoData.seedIfRequested(system: system)
        // `-startFocus YES`: start a 25-min session at launch (Dynamic Island screenshots and demos).
        if UserDefaults.standard.bool(forKey: "startFocus"), controller.active == nil {
            controller.start(tagID: nil, plannedMinutes: 25)
        }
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
    /// Two kinds of sticker:
    /// - classroom: NTAG 424 DNA with SUN (a new signed code on every tap; can't be cloned),
    /// - personal: any NTAG with a signed `dyme://tag/v1/…` URL written by "Pair a new sticker".
    func handleTag(url: URL?) {
        if let url, QRPayload.isQR(url) { return handleQR(url: url) }
        if let url, SUNVerifier.isSUN(url) { return handleClassroomTag(url) }
        switch tags.evaluateScan(url: url) {
        case .accepted(let tagID): toggleSession(tagID: tagID)
        case .notPaired: message = "This sticker isn't paired with this phone."
        case .invalidSignature: message = "This sticker was paired on another device."
        case .notADymeTag: if url != nil { message = "That's not a Dyme sticker." }
        }
        refresh()
    }

    private func handleClassroomTag(_ url: URL) {
        defer { refresh() }
        guard let keys = ClassroomKeys.load() else {
            message = "This is a classroom sticker. Add your class's setup code in Setup first."
            return
        }
        switch SUNVerifier.verify(url: url, keys: keys) {
        case .success(let reading):
            guard sunCounters.accept(reading) else {
                message = "That sticker code was already used. Tap the sticker itself again."
                return
            }
            toggleSession(tagID: reading.tagID)
        case .failure(.wrongKeyOrTag), .failure(.badSignature), .failure(.replayed):
            message = "This sticker belongs to a different class, or its code was changed."
        case .failure(.notSUN), .failure(.malformed):
            message = "Couldn't read that sticker. Try again."
        }
    }

    private func toggleSession(tagID: String) {
        do {
            let wasActive = controller.active != nil
            try controller.toggle(tagID: tagID)
            message = wasActive ? "Session ended. Nice work." : "Focus on. Detours are shielded."
        } catch {
            message = "Couldn't save the session: \(error.localizedDescription)"
        }
    }

    // MARK: Focus without a sticker

    /// One tap starts focus. Scores the same as a sticker-started session (`tagID == nil`).
    func startFocus(minutes: Double = 25) {
        controller.start(tagID: nil, plannedMinutes: minutes)
        message = nil
        refresh()
    }

    func endFocus() {
        do { try controller.end() } catch { message = "Couldn't save the session: \(error.localizedDescription)" }
        refresh()
    }

    // MARK: QR locks (block / unblock codes)

    lazy var qr = QRLockRegistry(secret: TagSecret.loadOrCreate())
    @Published var qrLocks: [QRLock] = []

    func reloadQRLocks() { qrLocks = qr.locks }

    @discardableResult
    func createQRLock(name: String, selection: FamilyActivitySelection) -> QRLock {
        let lock = qr.create(name: name)
        QRLockShield.saveSelection(selection, for: lock.id)
        reloadQRLocks()
        return lock
    }

    func updateQRLock(_ lock: QRLock, selection: FamilyActivitySelection) {
        qr.update(lock)
        QRLockShield.saveSelection(selection, for: lock.id)
        if lock.isBlocking { QRLockShield.apply(lockID: lock.id) }
        reloadQRLocks()
    }

    func deleteQRLock(_ lock: QRLock) {
        guard qr.delete(id: lock.id) else {
            message = "Scan the unblock code for \"\(lock.name)\" before deleting it."
            return
        }
        QRLockShield.removeSelection(for: lock.id)
        reloadQRLocks()
    }

    /// A scanned string: from the in-app camera, or a `dyme://qr/…` link the system Camera opened.
    func handleQR(string: String) {
        // A teacher's classroom setup code (`dyme424:<K1>:<K2>`, see docs/NFC_STICKERS.md).
        if let keys = SUNKeys(setupCode: string) {
            let replacing = classroomConfigured && ClassroomKeys.load() != keys
            ClassroomKeys.save(keys)
            classroomConfigured = true
            message = replacing ? "Switched to the new class code." : "Classroom stickers enabled. Tap your class sticker to focus."
            return
        }
        guard let url = URL(string: string), QRPayload.isQR(url) else {
            message = "That's not a Dyme QR code."
            return
        }
        handleQR(url: url)
    }

    private func handleQR(url: URL) {
        switch qr.evaluateScan(url: url) {
        case .accepted(let id, let action):
            guard var lock = qr.lock(id: id) else { return }
            guard authorized else { message = "Allow Screen Time access in Settings first."; return }
            switch action {
            case .block:
                QRLockShield.apply(lockID: id)
                if !lock.isBlocking {
                    lock.isBlocking = true
                    qr.update(lock)
                }
                message = "\(lock.name) blocked. Scan its unblock code to open them again."
            case .unblock:
                QRLockShield.remove(lockID: id)
                if lock.isBlocking {
                    lock.isBlocking = false
                    qr.update(lock)
                    message = "\(lock.name) unblocked."
                } else {
                    message = "\(lock.name) wasn't blocked."
                }
            }
        case .unknownLock: message = "This QR code's lock was deleted."
        case .invalidSignature: message = "This QR code was made on another phone."
        case .notADymeCode: message = "That's not a Dyme QR code."
        }
        reloadQRLocks()
    }

    // MARK: Classroom stickers (NTAG 424 DNA)

    @Published var classroomConfigured = ClassroomKeys.load() != nil
    private let sunCounters = SUNCounterStore()

    /// Returns false if the code isn't a valid `dyme424:<key>:<key>` setup code.
    func setClassroomCode(_ code: String) -> Bool {
        guard let keys = SUNKeys(setupCode: code) else { return false }
        ClassroomKeys.save(keys)
        classroomConfigured = true
        return true
    }

    func removeClassroomCode() {
        ClassroomKeys.remove()
        classroomConfigured = false
    }

    // MARK: Day review (Pro)

    func todayReview() -> DayReview? {
        guard let goal else { return nil }
        return system.review(day: DayKey(Date()), goal: goal)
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

    /// What friends in your groups may see about today: the score and streak, nothing else.
    var sharedToday: SharedDayResult? {
        today.map { SharedDayResult(evaluation: $0, streak: history.currentStreak()) }
    }

    func refresh() {
        reloadQRLocks()
        activeSession = controller.active
        if let goal { today = try? system.reevaluate(day: DayKey(Date()), goal: goal) }
        history = system.history()
    }
}
