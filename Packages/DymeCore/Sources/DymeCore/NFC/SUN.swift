import Foundation
import CommonCrypto

// MARK: - NTAG 424 DNA "Secure Unique NFC" (SUN) messages
//
// A 424 DNA tag configured for SDM (Secure Dynamic Messaging) rewrites part of its NDEF URL on every tap:
//
//     dyme://sun?picc_data=<32 hex>&cmac=<16 hex>
//
// - picc_data = AES-128-CBC(K_SDMMetaRead, IV 0)( 0xC7 ‖ UID(7) ‖ SDMReadCtr(3, LSB first) ‖ random(5) )
// - cmac      = truncated AES-CMAC with a session key derived from K_SDMFileRead, the UID and the counter.
//
// The counter goes up on every tap and the tag signs it, so a copied URL, a screenshot or a cloned
// sticker can't produce a *new* valid message. Replays of an old one are caught by `SUNCounterStore`.
// Algorithm and test vectors: NXP AN12196 "NTAG 424 DNA and NTAG 424 DNA TagTamper features and hints".
//
// Tag configuration this verifier expects (see docs/NFC_STICKERS.md):
//   SDM on, UID + counter mirroring on, encrypted PICC data, SDMMACInputOffset == SDMMACOffset
//   (so the MAC is computed over an empty input), no encrypted file data.

/// The two AES-128 keys a school (or a single user) configures on its 424 DNA stickers.
public struct SUNKeys: Hashable, Sendable {
    public let metaRead: [UInt8]   // K_SDMMetaRead: decrypts picc_data
    public let fileRead: [UInt8]   // K_SDMFileRead: derives the CMAC session key

    public init?(metaRead: [UInt8], fileRead: [UInt8]) {
        guard metaRead.count == 16, fileRead.count == 16 else { return nil }
        self.metaRead = metaRead
        self.fileRead = fileRead
    }

    /// Parses a setup code `dyme424:<32 hex meta-read key>:<32 hex file-read key>` (spaces ignored).
    public init?(setupCode: String) {
        let parts = setupCode.replacingOccurrences(of: " ", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ":")
        guard parts.count == 3, parts[0].lowercased() == "dyme424",
              let meta = Hex.decode(String(parts[1])), let file = Hex.decode(String(parts[2]))
        else { return nil }
        self.init(metaRead: meta, fileRead: file)
    }

    public var setupCode: String { "dyme424:\(Hex.encode(metaRead)):\(Hex.encode(fileRead))" }
}

/// What a valid tap tells us.
public struct SUNReading: Hashable, Sendable {
    public let uid: [UInt8]
    public let counter: UInt32
    /// Stable identifier for this physical sticker.
    public var tagID: String { "424-" + Hex.encode(uid) }
}

public enum SUNError: Error, Equatable, Sendable {
    /// The URL doesn't carry SUN parameters (it may be a classic Dyme sticker).
    case notSUN
    case malformed
    /// picc_data didn't decrypt to a UID + counter block: wrong meta-read key, or not our tag.
    case wrongKeyOrTag
    /// The signature doesn't match: wrong file-read key, or a forged / edited URL.
    case badSignature
    /// A message we've already accepted (or an older one): a copied URL or screenshot.
    case replayed
}

public enum SUNVerifier {
    /// Query names used by NXP's examples (`picc_data`/`cmac`) and the short form (`e`/`c`).
    static let piccNames = ["picc_data", "e"]
    static let cmacNames = ["cmac", "c"]

    public static func isSUN(_ url: URL) -> Bool {
        let q = query(url)
        return piccNames.contains { q[$0] != nil } && cmacNames.contains { q[$0] != nil }
    }

    /// Checks the cryptography only. Use `SUNCounterStore.accept` afterwards to reject replays.
    public static func verify(url: URL, keys: SUNKeys) -> Result<SUNReading, SUNError> {
        let q = query(url)
        guard let piccHex = piccNames.lazy.compactMap({ q[$0] }).first,
              let cmacHex = cmacNames.lazy.compactMap({ q[$0] }).first
        else { return .failure(.notSUN) }
        guard let picc = Hex.decode(piccHex), picc.count == 16,
              let mac = Hex.decode(cmacHex), mac.count == 8
        else { return .failure(.malformed) }
        return verify(piccData: picc, cmac: mac, keys: keys)
    }

    public static func verify(piccData: [UInt8], cmac: [UInt8], keys: SUNKeys) -> Result<SUNReading, SUNError> {
        guard let plain = AES128.decryptCBC(piccData, key: keys.metaRead), plain.count == 16 else {
            return .failure(.malformed)
        }
        // PICCDataTag: bit 7 = UID mirrored, bit 6 = counter mirrored, bits 0-3 = UID length (7).
        guard plain[0] == 0xC7 else { return .failure(.wrongKeyOrTag) }
        let uid = Array(plain[1...7])
        let ctrBytes = Array(plain[8...10])
        let counter = UInt32(ctrBytes[0]) | UInt32(ctrBytes[1]) << 8 | UInt32(ctrBytes[2]) << 16

        let expected = sdmMAC(uid: uid, counterLSB: ctrBytes, fileReadKey: keys.fileRead, input: [])
        guard constantTimeEqual(expected, cmac) else { return .failure(.badSignature) }
        return .success(SUNReading(uid: uid, counter: counter))
    }

    /// AN12196 §3.3/§3.4: session key = CMAC(K_SDMFileRead, SV2), MAC = CMAC(session key, input),
    /// truncated to the 8 odd-indexed bytes.
    static func sdmMAC(uid: [UInt8], counterLSB: [UInt8], fileReadKey: [UInt8], input: [UInt8]) -> [UInt8] {
        let sv2: [UInt8] = [0x3C, 0xC3, 0x00, 0x01, 0x00, 0x80] + uid + counterLSB
        let sessionKey = AES128.cmac(key: fileReadKey, message: sv2)
        let full = AES128.cmac(key: sessionKey, message: input)
        return stride(from: 1, to: 16, by: 2).map { full[$0] }
    }

    private static func query(_ url: URL) -> [String: String] {
        var out: [String: String] = [:]
        for item in URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? [] {
            if let v = item.value { out[item.name.lowercased()] = v }
        }
        return out
    }

    private static func constantTimeEqual(_ a: [UInt8], _ b: [UInt8]) -> Bool {
        guard a.count == b.count else { return false }
        return zip(a, b).reduce(0) { $0 | ($1.0 ^ $1.1) } == 0
    }
}

/// Remembers the highest counter accepted per sticker, so each tap's message works only once on this phone.
///
/// Limitation: the counter lives on *this* phone. A student who reads the sticker with another app and
/// keeps the URL could use it once later on their own phone. Unlock windows limit the damage, and
/// server-side validation (one counter per sticker for the whole school) closes it. See docs/NFC_STICKERS.md.
public struct SUNCounterStore: @unchecked Sendable { // UserDefaults is thread-safe
    private let defaults: UserDefaults
    private static let key = "dyme.sunCounters"

    public init(defaults: UserDefaults = AppGroup.defaults) { self.defaults = defaults }

    public func lastCounter(for tagID: String) -> UInt32? {
        (defaults.dictionary(forKey: Self.key)?[tagID] as? NSNumber)?.uint32Value
    }

    /// Returns false (and stores nothing) when the reading is not newer than the last accepted one.
    public func accept(_ reading: SUNReading) -> Bool {
        if let last = lastCounter(for: reading.tagID), reading.counter <= last { return false }
        var all = defaults.dictionary(forKey: Self.key) ?? [:]
        all[reading.tagID] = NSNumber(value: reading.counter)
        defaults.set(all, forKey: Self.key)
        return true
    }
}

// MARK: - Crypto primitives (CommonCrypto: CryptoKit has no raw AES block / CMAC)

enum AES128 {
    static func encryptBlock(_ block: [UInt8], key: [UInt8]) -> [UInt8] {
        precondition(block.count == 16 && key.count == 16)
        return crypt(CCOperation(kCCEncrypt), CCOptions(kCCOptionECBMode), block, key: key, iv: nil)!
    }

    static func decryptCBC(_ data: [UInt8], key: [UInt8], iv: [UInt8] = Array(repeating: 0, count: 16)) -> [UInt8]? {
        guard data.count % 16 == 0, key.count == 16 else { return nil }
        return crypt(CCOperation(kCCDecrypt), 0, data, key: key, iv: iv)
    }

    /// AES-CMAC, RFC 4493.
    static func cmac(key: [UInt8], message: [UInt8]) -> [UInt8] {
        let l = encryptBlock([UInt8](repeating: 0, count: 16), key: key)
        let k1 = shiftAndXor(l)
        let k2 = shiftAndXor(k1)

        let n = max(1, (message.count + 15) / 16)
        let complete = !message.isEmpty && message.count % 16 == 0
        var last = Array(message[((n - 1) * 16)...])
        if complete {
            last = xor(last, k1)
        } else {
            last.append(0x80)
            last += [UInt8](repeating: 0, count: 16 - last.count)
            last = xor(last, k2)
        }
        var x = [UInt8](repeating: 0, count: 16)
        for i in 0..<(n - 1) {
            x = encryptBlock(xor(x, Array(message[(i * 16)..<(i * 16 + 16)])), key: key)
        }
        return encryptBlock(xor(x, last), key: key)
    }

    private static func shiftAndXor(_ b: [UInt8]) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: 16)
        for i in 0..<16 {
            out[i] = b[i] << 1 | (i < 15 ? b[i + 1] >> 7 : 0)
        }
        if b[0] & 0x80 != 0 { out[15] ^= 0x87 }
        return out
    }

    private static func xor(_ a: [UInt8], _ b: [UInt8]) -> [UInt8] { zip(a, b).map { $0 ^ $1 } }

    private static func crypt(_ op: CCOperation, _ options: CCOptions, _ input: [UInt8],
                              key: [UInt8], iv: [UInt8]?) -> [UInt8]? {
        var out = [UInt8](repeating: 0, count: input.count + kCCBlockSizeAES128)
        var moved = 0
        let status = CCCrypt(op, CCAlgorithm(kCCAlgorithmAES), options, key, key.count, iv,
                             input, input.count, &out, out.count, &moved)
        guard status == kCCSuccess else { return nil }
        return Array(out.prefix(moved))
    }
}

enum Hex {
    static func decode(_ s: String) -> [UInt8]? {
        let chars = Array(s.utf8)
        guard chars.count % 2 == 0 else { return nil }
        var out: [UInt8] = []
        out.reserveCapacity(chars.count / 2)
        var i = 0
        while i < chars.count {
            guard let hi = nibble(chars[i]), let lo = nibble(chars[i + 1]) else { return nil }
            out.append(hi << 4 | lo)
            i += 2
        }
        return out
    }

    static func encode(_ bytes: [UInt8]) -> String { bytes.map { String(format: "%02X", $0) }.joined() }

    private static func nibble(_ c: UInt8) -> UInt8? {
        switch c {
        case 48...57: return c - 48
        case 65...70: return c - 55
        case 97...102: return c - 87
        default: return nil
        }
    }
}
