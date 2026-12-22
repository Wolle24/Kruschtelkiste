import Foundation
import Security

/// Keeps the server and its token in the keychain of this device.
enum Keychain {
    private static let query: [CFString: Any] = [
        kSecClass: kSecClassGenericPassword,
        kSecAttrService: "kruschtelkiste",
        kSecAttrAccount: "server",
    ]

    static func load() -> Data? {
        var result: CFTypeRef?
        let search = query.merging([kSecReturnData: true]) { $1 }
        return SecItemCopyMatching(search as CFDictionary, &result) == errSecSuccess ? result as? Data : nil
    }

    static func save(_ data: Data) {
        SecItemDelete(query as CFDictionary)
        let item = query.merging([
            kSecValueData: data,
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]) { $1 }
        SecItemAdd(item as CFDictionary, nil)
    }
}
