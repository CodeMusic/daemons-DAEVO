import DaevoCore
import Foundation

@MainActor enum AppModel {
    static func screens() -> Screens { Screens(keys: Keychain(), notes: Remembered()) }
}

/// The hub's address and this TV's id. Neither is a secret.
private final class Remembered: Notes {
    var address: String? {
        get { UserDefaults.standard.string(forKey: "hub-address") }
        set { UserDefaults.standard.set(newValue, forKey: "hub-address") }
    }
    var device: String? {
        get { UserDefaults.standard.string(forKey: "device-id") }
        set { UserDefaults.standard.set(newValue, forKey: "device-id") }
    }
}
