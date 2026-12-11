import Foundation

/// Minimal HTTP abstraction so the scholarly clients can be tested with canned responses.
public protocol HTTPClient: Sendable {
    func get(_ url: URL, headers: [String: String]) async throws -> (data: Data, status: Int, headers: [String: String])
}

public struct URLSessionHTTPClient: HTTPClient {
    public let session: URLSession

    public init(session: URLSession = .shared) { self.session = session }

    public func get(_ url: URL, headers: [String: String]) async throws -> (data: Data, status: Int, headers: [String: String]) {
        var req = URLRequest(url: url, timeoutInterval: 15)
        // Generic client name: no user or device details.
        req.setValue("Dyme/0.1 (iOS reading app)", forHTTPHeaderField: "User-Agent")
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        let (data, response) = try await session.data(for: req)
        let http = response as? HTTPURLResponse
        let h = (http?.allHeaderFields ?? [:]).reduce(into: [String: String]()) { acc, kv in
            if let k = kv.key as? String, let v = kv.value as? String { acc[k.lowercased()] = v }
        }
        return (data, http?.statusCode ?? 0, h)
    }
}

public enum ScholarlyError: Error, Equatable, Sendable {
    case rateLimited(retryAfter: Double?)
    case dailyBudgetExhausted
    case http(Int)
    case decoding
}
