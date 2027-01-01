import DaevoCore
import Foundation
import os
import Security

/// One thing kept for this TV: its key by default.
struct Keychain: KeyStore {
    var account = "hub-key"

    private var item: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "ca.codemusic.daevo", kSecAttrAccount: account]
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
        if status != errSecSuccess { Logger().error("\(account) was not kept: \(status)") }
        return status == errSecSuccess
    }

    func clear() { SecItemDelete(item as CFDictionary) }
}
