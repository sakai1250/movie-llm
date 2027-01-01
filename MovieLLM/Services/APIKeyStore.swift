import Foundation
import Security

protocol APIKeyStoring {
    func read() -> String?
    func write(_ key: String) throws
    func delete()
}

struct KeychainError: LocalizedError {
    let status: OSStatus
    var errorDescription: String? { "キーチェーンに保存できませんでした（コード \(status)）。" }
}

/// Keeps one API key in the Keychain. It never leaves this device through a backup.
struct KeychainAPIKeyStore: APIKeyStoring {
    static let claudeAccount = "anthropic-api-key"
    static let geminiAccount = "gemini-api-key"

    var service = Bundle.main.bundleIdentifier ?? "MovieLLM"
    var account = KeychainAPIKeyStore.claudeAccount

    private var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    func read() -> String? {
        var query = query
        query[kSecReturnData as String] = true
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data
        else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func write(_ key: String) throws {
        delete()
        var attributes = query
        attributes[kSecValueData as String] = Data(key.utf8)
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }

    func delete() {
        SecItemDelete(query as CFDictionary)
    }
}
