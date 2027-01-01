import DaevoCore
import Foundation
import os
import Security

/// The TV's key, and nothing else.
struct Keychain: KeyStore {
    private var item: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "ca.codemusic.daevo", kSecAttrAccount: "hub-key"]
    }

    func get() -> String? {
        var query = item
        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne
        var found: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess,
              let data = found as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func set(_ key: String) -> Bool {
        clear()
        var new = item
        new[kSecValueData] = Data(key.utf8)
        new[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(new as CFDictionary, nil)
        if status != errSecSuccess { Logger().error("the key was not kept: \(status)") }
        return status == errSecSuccess
    }

    func clear() { SecItemDelete(item as CFDictionary) }
}
