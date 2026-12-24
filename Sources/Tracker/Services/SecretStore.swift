import Foundation
import Security

/// Key storage. The shared API key uses the Keychain, falling back to UserDefaults if the Keychain refuses (it can
/// on some sideloaded builds) so it is never silently lost. The key from signing in is never put in UserDefaults:
/// losing it only means signing in again.
enum SecretStore {
    private static let service = "app.tracker"
    static let sharedKey = "apiKey"
    static let phoneKey = "phoneKey"

    private static func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }

    static func read(_ account: String) -> String? {
        var q = query(account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        if SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data, let s = String(data: data, encoding: .utf8) {
            return s
        }
        return UserDefaults.standard.string(forKey: "fallback.\(account)")
    }

    static func write(_ value: String, account: String) {
        SecItemDelete(query(account) as CFDictionary)
        var add = query(account)
        add[kSecValueData as String] = Data(value.utf8)
        if SecItemAdd(add as CFDictionary, nil) == errSecSuccess {
            UserDefaults.standard.removeObject(forKey: "fallback.\(account)")
        } else {
            UserDefaults.standard.set(value, forKey: "fallback.\(account)")
        }
    }

    /// Keychain only, and never copied to another phone. "After first unlock" lets the notification buttons
    /// work from the Lock Screen. Returns false when the Keychain refuses.
    static func writePhoneKey(_ value: String) -> Bool {
        SecItemDelete(query(phoneKey) as CFDictionary)
        var add = query(phoneKey)
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }

    static func delete(_ account: String) {
        SecItemDelete(query(account) as CFDictionary)
        UserDefaults.standard.removeObject(forKey: "fallback.\(account)")
    }
}
