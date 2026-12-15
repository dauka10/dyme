import Foundation
import CryptoKit

/// A self-imposed app block controlled by a pair of printed QR codes.
///
/// The user makes a lock in Settings: picks apps, then prints a **block** code and an **unblock** code.
/// Scanning the block code shields the apps; only the unblock code (kept somewhere inconvenient)
/// lifts the shield. The codes carry no app list: Screen Time tokens never leave the phone.
public struct QRLock: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public var name: String
    public var createdAt: Date
    public var isBlocking: Bool

    public init(id: String = UUID().uuidString, name: String, createdAt: Date = Date(), isBlocking: Bool = false) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.isBlocking = isBlocking
    }
}

/// What a Dyme QR code encodes:
///
///     dyme://qr/v1/<lockID>/<block|unblock>?s=<signature>
///
/// `s` is a truncated HMAC-SHA256 over the lock ID *and* the action, keyed by the per-install secret,
/// so a block code can't be edited into an unblock code and codes from another phone don't verify.
/// Being a URL, the system Camera app can also open it.
public struct QRPayload: Hashable, Sendable {
    public enum Action: String, Sendable, CaseIterable { case block, unblock }

    public let lockID: String
    public let action: Action
    public let signature: String

    public init(lockID: String, action: Action, signature: String) {
        self.lockID = lockID
        self.action = action
        self.signature = signature
    }

    public var url: URL {
        var c = URLComponents()
        c.scheme = TagPayload.scheme
        c.host = "qr"
        c.path = "/v1/\(lockID)/\(action.rawValue)"
        c.queryItems = [URLQueryItem(name: "s", value: signature)]
        return c.url!
    }

    public init?(url: URL) {
        guard url.scheme == TagPayload.scheme, url.host == "qr" else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }
        guard parts.count == 3, parts[0] == "v1", !parts[1].isEmpty,
              let action = Action(rawValue: parts[2]),
              let sig = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "s" })?.value
        else { return nil }
        self.init(lockID: parts[1], action: action, signature: sig)
    }

    public static func isQR(_ url: URL) -> Bool { url.scheme == TagPayload.scheme && url.host == "qr" }
}

/// Stores QR locks in the App Group and mints / verifies their codes.
public struct QRLockRegistry {
    private let key: SymmetricKey
    private let defaults: UserDefaults
    private static let locksKey = "dyme.qr.locks"

    public init(secret: Data, defaults: UserDefaults = AppGroup.defaults) {
        self.key = SymmetricKey(data: secret)
        self.defaults = defaults
    }

    // MARK: Locks

    public var locks: [QRLock] {
        guard let data = defaults.data(forKey: Self.locksKey),
              let locks = try? JSONDecoder().decode([QRLock].self, from: data) else { return [] }
        return locks.sorted { $0.createdAt < $1.createdAt }
    }

    public func lock(id: String) -> QRLock? { locks.first { $0.id == id } }

    /// True while any lock is shielding apps.
    public var anyBlocking: Bool { locks.contains { $0.isBlocking } }

    /// For the shield extension, which has no signing secret and only needs to pick its wording.
    public static func anyBlocking(defaults: UserDefaults = AppGroup.defaults) -> Bool {
        QRLockRegistry(secret: Data(), defaults: defaults).anyBlocking
    }

    @discardableResult
    public func create(name: String) -> QRLock {
        let lock = QRLock(name: name)
        save(locks + [lock])
        return lock
    }

    public func update(_ lock: QRLock) {
        save(locks.map { $0.id == lock.id ? lock : $0 })
    }

    /// Deleting a lock that is blocking would be a way around it, so that's refused.
    @discardableResult
    public func delete(id: String) -> Bool {
        guard let lock = lock(id: id), !lock.isBlocking else { return false }
        save(locks.filter { $0.id != id })
        return true
    }

    private func save(_ locks: [QRLock]) {
        if let data = try? JSONEncoder().encode(locks) { defaults.set(data, forKey: Self.locksKey) }
    }

    // MARK: Codes

    public func payload(for lock: QRLock, action: QRPayload.Action) -> QRPayload {
        QRPayload(lockID: lock.id, action: action, signature: sign(lock.id, action))
    }

    public enum ScanResult: Equatable, Sendable {
        case accepted(lockID: String, action: QRPayload.Action)
        case unknownLock
        case invalidSignature
        case notADymeCode
    }

    public func evaluateScan(url: URL?) -> ScanResult {
        guard let url, let p = QRPayload(url: url) else { return .notADymeCode }
        let expected = Data(sign(p.lockID, p.action).utf8)
        let given = Data(p.signature.utf8)
        guard expected.count == given.count,
              zip(expected, given).reduce(0, { $0 | ($1.0 ^ $1.1) }) == 0
        else { return .invalidSignature }
        guard lock(id: p.lockID) != nil else { return .unknownLock }
        return .accepted(lockID: p.lockID, action: p.action)
    }

    private func sign(_ lockID: String, _ action: QRPayload.Action) -> String {
        // Domain-separated from NFC tag signatures, which use the same secret.
        let message = Data("qr|v1|\(lockID)|\(action.rawValue)".utf8)
        let mac = HMAC<SHA256>.authenticationCode(for: message, using: key)
        return Data(mac).prefix(12).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
