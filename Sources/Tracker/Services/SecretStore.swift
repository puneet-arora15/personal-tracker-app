import Foundation
import Security

/// Keeps this phone's sign-in key in the Keychain and nowhere else: losing it only means signing in again.
enum SecretStore {
    private static let phoneKey = "phoneKey"

    private static func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "app.tracker", kSecAttrAccount as String: account]
    }

    static func readPhoneKey() -> String? {
        var q = query(phoneKey)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Never copied to another phone. "After first unlock" lets the notification buttons work from the Lock Screen.
    /// Returns false when the Keychain refuses.
    static func writePhoneKey(_ value: String) -> Bool {
        deletePhoneKey()
        var add = query(phoneKey)
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }

    static func deletePhoneKey() { SecItemDelete(query(phoneKey) as CFDictionary) }

    /// Earlier versions could store a pasted full-access key; make sure none is left behind.
    static func deleteOldSharedKey() {
        SecItemDelete(query("apiKey") as CFDictionary)
        UserDefaults.standard.removeObject(forKey: "fallback.apiKey")
    }
}
