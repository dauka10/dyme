import Foundation
import CryptoKit

/// The payload we write onto an NFC sticker, as an NDEF URI record:
///
///     dyme://tag/v1/<tagID>?s=<signature>
///
/// - `tagID` is a random UUID created when the user pairs a sticker.
/// - `s` is a truncated HMAC-SHA256 of the tag ID, keyed by a per-install secret kept in the Keychain.
///   A sticker paired on someone else's phone (or a cloned URL with a guessed ID) won't verify.
/// - Being a URL also enables the "background tag reading" slit: tapping the sticker with the app
///   closed opens the app through the universal or custom URL.
public struct TagPayload: Hashable, Sendable {
    public static let scheme = "dyme"
    public let tagID: String
    public let signature: String

    public init(tagID: String, signature: String) {
        self.tagID = tagID
        self.signature = signature
    }

    public var url: URL {
        var c = URLComponents()
        c.scheme = Self.scheme
        c.host = "tag"
        c.path = "/v1/\(tagID)"
        c.queryItems = [URLQueryItem(name: "s", value: signature)]
        return c.url!
    }

    public init?(url: URL) {
        guard url.scheme == Self.scheme, url.host == "tag" else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }
        guard parts.count == 2, parts[0] == "v1", !parts[1].isEmpty,
              let sig = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "s" })?.value
        else { return nil }
        self.tagID = parts[1]
        self.signature = sig
    }
}

/// Mints and verifies tag payloads, and remembers which stickers are paired.
public struct TagRegistry: Sendable {
    private let key: SymmetricKey
    private let defaults: UserDefaults
    private static let pairedKey = "dyme.pairedTags"

    public init(secret: Data, defaults: UserDefaults = AppGroup.defaults) {
        self.key = SymmetricKey(data: secret)
        self.defaults = defaults
    }

    public func mint(tagID: String = UUID().uuidString) -> TagPayload {
        TagPayload(tagID: tagID, signature: sign(tagID))
    }

    public func verify(_ payload: TagPayload) -> Bool {
        // Constant-time comparison of the signatures.
        let expected = Data(sign(payload.tagID).utf8)
        let given = Data(payload.signature.utf8)
        guard expected.count == given.count else { return false }
        return zip(expected, given).reduce(0) { $0 | ($1.0 ^ $1.1) } == 0
    }

    // MARK: Pairing

    public var pairedTagIDs: Set<String> {
        Set(defaults.stringArray(forKey: Self.pairedKey) ?? [])
    }

    public func pair(_ payload: TagPayload) {
        defaults.set(Array(pairedTagIDs.union([payload.tagID])), forKey: Self.pairedKey)
    }

    public func unpair(tagID: String) {
        defaults.set(Array(pairedTagIDs.subtracting([tagID])), forKey: Self.pairedKey)
    }

    public enum ScanResult: Equatable, Sendable {
        case accepted(tagID: String)
        case notPaired
        case invalidSignature
        case notADymeTag
    }

    public func evaluateScan(url: URL?) -> ScanResult {
        guard let url, let payload = TagPayload(url: url) else { return .notADymeTag }
        guard verify(payload) else { return .invalidSignature }
        guard pairedTagIDs.contains(payload.tagID) else { return .notPaired }
        return .accepted(tagID: payload.tagID)
    }

    private func sign(_ tagID: String) -> String {
        let mac = HMAC<SHA256>.authenticationCode(for: Data(tagID.utf8), using: key)
        return Data(mac).prefix(12).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
