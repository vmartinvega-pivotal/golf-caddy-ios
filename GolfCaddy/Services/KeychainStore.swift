import Foundation
import Security

enum KeychainStore {
    private static let service = "com.vicentemartinvega.golfcaddy.auth"
    private static let keys = ["cf_access_client_id", "cf_access_client_secret", "cf_authorization_cookie"]

    private static func query(_ key: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
    }

    // The user's explicit hands-free workflow needs Access credentials after screen lock.
    // Still device-bound, inaccessible before first unlock after reboot; never stored in plaintext.
    @discardableResult
    static func save(_ value: String, key: String) -> Bool {
        let base = query(key)
        let attrs: [String: Any] = [
            kSecValueData as String: Data(value.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let status = SecItemUpdate(base as CFDictionary, attrs as CFDictionary)
        if status == errSecSuccess { return true }
        guard status == errSecItemNotFound else { return false } // never delete on failure
        let item = base.merging(attrs) { _, new in new }
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    // Called only when the app is active/unlocked. Change the attribute in place; no delete/re-add,
    // no secret logging, and retry on the next foreground activation if an item can't be migrated.
    @discardableResult
    static func migrateForBackgroundAccess() -> Bool {
        var ok = true
        let attrs = [kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        for key in keys {
            let status = SecItemUpdate(query(key) as CFDictionary, attrs as CFDictionary)
            if status != errSecSuccess && status != errSecItemNotFound { ok = false }
        }
        return ok
    }

    static func load(key: String) -> String? {
        var item = query(key)
        item[kSecReturnData as String] = true
        item[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        let status = SecItemCopyMatching(item as CFDictionary, &result)
        guard status == errSecSuccess,
              let data = result as? Data,
              let str = String(data: data, encoding: .utf8) else { return nil }
        return str
    }

    @discardableResult
    static func delete(key: String) -> Bool {
        let status = SecItemDelete(query(key) as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
}
