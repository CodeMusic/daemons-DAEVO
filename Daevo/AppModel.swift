import DaevoCore
import Foundation

@MainActor enum AppModel {
    static func screens() -> Screens { Screens(keys: Keychain(), notes: Remembered()) }
}

/// The hub's address and this TV's id. Neither is a secret; the id is kept beside the key so that a reinstall is the same TV.
private final class Remembered: Notes {
    var address: String? {
        get { UserDefaults.standard.string(forKey: "hub-address") }
        set { UserDefaults.standard.set(newValue, forKey: "hub-address") }
    }
    private let id = Keychain(account: "device-id")
    var device: String? {
        get {
            if let kept = id.get() { return kept }
            // where it was kept before
            guard let old = UserDefaults.standard.string(forKey: "device-id") else { return nil }
            _ = id.set(old)
            return old
        }
        set {
            if let newValue { _ = id.set(newValue) } else { id.clear() }
        }
    }
}
