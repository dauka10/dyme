import Foundation
import Security
import DymeCore

/// The NTAG 424 DNA keys for classroom stickers (see docs/NFC_STICKERS.md), kept in the Keychain.
///
/// MVP trade-off: the keys live on each phone, so a jailbroken phone could extract them. That's acceptable
/// for a one-school pilot (rotate keys each term). Phase 2 moves verification to the server.
enum ClassroomKeys {
    private static let account = "dyme.classroom.sunKeys"

    static func load() -> SUNKeys? {
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
        ]
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let data = out as? Data, let code = String(data: data, encoding: .utf8)
        else { return nil }
        return SUNKeys(setupCode: code)
    }

    static func save(_ keys: SUNKeys) {
        remove()
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: account,
            kSecValueData as String: Data(keys.setupCode.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        SecItemAdd(q as CFDictionary, nil)
    }

    static func remove() {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: account]
        SecItemDelete(q as CFDictionary)
    }
}
