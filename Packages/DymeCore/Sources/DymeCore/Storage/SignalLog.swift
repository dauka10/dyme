import Foundation

/// Append-only, one-JSON-object-per-line log, one file per day.
///
/// Writers: the app, DeviceActivityMonitor extension, ShieldAction extension.
/// Writes go through NSFileCoordinator because those run in separate processes.
public struct SignalLog: Sendable {
    public let directory: URL
    public let calendar: Calendar

    public init(directory: URL = AppGroup.containerURL.appendingPathComponent("signals", isDirectory: true),
                calendar: Calendar = .current) {
        self.directory = directory
        self.calendar = calendar
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    public func fileURL(for day: DayKey) -> URL {
        directory.appendingPathComponent("signals-\(day.rawValue).jsonl")
    }

    public func append(_ signal: Signal) throws {
        let day = DayKey(signal.timestamp, calendar: calendar)
        let url = fileURL(for: day)
        var line = try Self.encoder.encode(signal)
        line.append(0x0A) // \n

        var coordError: NSError?
        var writeError: Error?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forMerging, error: &coordError) { u in
            do {
                if !FileManager.default.fileExists(atPath: u.path) {
                    try line.write(to: u, options: .atomic)
                } else {
                    let h = try FileHandle(forWritingTo: u)
                    defer { try? h.close() }
                    try h.seekToEnd()
                    try h.write(contentsOf: line)
                }
            } catch { writeError = error }
        }
        if let e = coordError ?? writeError { throw e }
    }

    /// All signals for a day. Corrupt lines are skipped, not fatal.
    public func signals(for day: DayKey) -> [Signal] {
        let url = fileURL(for: day)
        var data: Data?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: nil) { u in
            data = try? Data(contentsOf: u)
        }
        guard let data else { return [] }
        return data.split(separator: 0x0A).compactMap { try? Self.decoder.decode(Signal.self, from: Data($0)) }
    }

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}
