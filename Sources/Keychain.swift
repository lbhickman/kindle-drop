import Foundation
import Security

/// Keeps the Gmail app password in the Mac's login keychain.
enum Keychain {
    static let service = "local.kindledrop.gmail-app-password"

    private static func query(account: String) -> [String: Any] {
        return [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    @discardableResult
    static func save(password: String, account: String) -> Bool {
        SecItemDelete(query(account: account) as CFDictionary)
        var item = query(account: account)
        item[kSecValueData as String] = Data(password.utf8)
        item[kSecAttrLabel as String] = "Kindle Drop (Gmail app password)"
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    static func password(account: String) -> String? {
        var request = query(account: account)
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func delete(account: String) {
        SecItemDelete(query(account: account) as CFDictionary)
    }
}
