import Foundation

/// Something the user sent to Dyme to read: from the share extension, file import or paste.
public struct InboxItem: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var addedAt: Date
    public var title: String
    public var sourceURL: URL?
    /// File name inside `ReadingInbox.filesDirectory` when we hold a local PDF.
    public var localFileName: String?
    public var verification: VerificationResult?
    public var lastOpenedAt: Date?

    public init(id: UUID = UUID(), addedAt: Date = Date(), title: String, sourceURL: URL? = nil,
                localFileName: String? = nil, verification: VerificationResult? = nil) {
        self.id = id
        self.addedAt = addedAt
        self.title = title
        self.sourceURL = sourceURL
        self.localFileName = localFileName
        self.verification = verification
    }

    public var isVerified: Bool { verification?.countsAsScholarly ?? false }
    public var displayTitle: String { verification?.paper?.title ?? title }

    /// Where to download a PDF from if we don't hold one yet.
    public var downloadablePDF: URL? {
        if let oa = verification?.paper?.openAccessPDF { return oa }
        if let id = verification?.matchedIdentifier, let u = id.directPDFURL { return u }
        if let src = sourceURL {
            if src.pathExtension.lowercased() == "pdf" { return src }
            if let u = PaperIdentifier.extract(from: src).lazy.compactMap(\.directPDFURL).first { return u }
        }
        return nil
    }
}

/// JSON-backed reading list in the App Group. Written by the share extension, read by the app.
public struct ReadingInbox: Sendable {
    public let indexURL: URL
    public let filesDirectory: URL

    public init(root: URL = AppGroup.containerURL) {
        indexURL = root.appendingPathComponent("inbox.json")
        filesDirectory = root.appendingPathComponent("inbox-files", isDirectory: true)
        try? FileManager.default.createDirectory(at: filesDirectory, withIntermediateDirectories: true)
    }

    public func items() -> [InboxItem] {
        var out: [InboxItem] = []
        NSFileCoordinator().coordinate(readingItemAt: indexURL, options: [], error: nil) { u in
            if let data = try? Data(contentsOf: u),
               let decoded = try? SignalLog.decoder.decode([InboxItem].self, from: data) { out = decoded }
        }
        return out.sorted { $0.addedAt > $1.addedAt }
    }

    /// Insert or replace by id. A second share of the same verified paper (same DOI or OpenAlex ID) updates
    /// the existing entry instead of duplicating it.
    @discardableResult
    public func upsert(_ item: InboxItem) throws -> InboxItem {
        var saved = item
        try mutate { list in
            if let i = list.firstIndex(where: { $0.id == item.id || Self.samePaper($0, item) }) {
                saved.id = list[i].id
                saved.addedAt = list[i].addedAt
                saved.localFileName = item.localFileName ?? list[i].localFileName
                saved.lastOpenedAt = list[i].lastOpenedAt
                list[i] = saved
            } else {
                list.append(saved)
            }
        }
        return saved
    }

    public func remove(id: UUID) throws {
        try mutate { list in
            if let i = list.firstIndex(where: { $0.id == id }) {
                if let f = list[i].localFileName { try? FileManager.default.removeItem(at: fileURL(f)) }
                list.remove(at: i)
            }
        }
    }

    /// Copies a file (e.g. a shared PDF) into the inbox and returns its stored name.
    public func importFile(at source: URL) throws -> String {
        let ext = source.pathExtension.isEmpty ? "pdf" : source.pathExtension
        let name = "\(UUID().uuidString).\(ext)"
        try FileManager.default.copyItem(at: source, to: fileURL(name))
        return name
    }

    /// Stores downloaded bytes, refusing anything that isn't a PDF.
    public func storePDF(_ data: Data) throws -> String {
        guard data.starts(with: Data("%PDF".utf8)) else { throw InboxError.notAPDF }
        let name = "\(UUID().uuidString).pdf"
        try data.write(to: fileURL(name), options: .atomic)
        return name
    }

    public func fileURL(_ name: String) -> URL { filesDirectory.appendingPathComponent(name) }

    public enum InboxError: Error { case notAPDF }

    // MARK: - Private

    private func mutate(_ body: (inout [InboxItem]) throws -> Void) throws {
        var coordError: NSError?
        var bodyError: Error?
        NSFileCoordinator().coordinate(writingItemAt: indexURL, options: .forMerging, error: &coordError) { u in
            do {
                var list = (try? Data(contentsOf: u)).flatMap { try? SignalLog.decoder.decode([InboxItem].self, from: $0) } ?? []
                try body(&list)
                try SignalLog.encoder.encode(list).write(to: u, options: .atomic)
            } catch { bodyError = error }
        }
        if let e = coordError ?? bodyError { throw e }
    }

    static func samePaper(_ a: InboxItem, _ b: InboxItem) -> Bool {
        guard let pa = a.verification?.paper, let pb = b.verification?.paper else { return false }
        if let x = pa.doi, let y = pb.doi { return x == y }
        if let x = pa.openAlexID, let y = pb.openAlexID { return x == y }
        return false
    }
}
