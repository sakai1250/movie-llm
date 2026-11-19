import Foundation
import Security

enum SecretAccount: String, Sendable {
    case anthropic = "anthropic-api-key"
    case tmdb = "tmdb-api-key"
}

/// API キーなどの秘密情報の保存先。
protocol SecretStore: Sendable {
    func read(_ account: SecretAccount) -> String?
    func write(_ value: String, for account: SecretAccount) throws
    func delete(_ account: SecretAccount)
}

enum KeychainError: LocalizedError {
    case status(OSStatus)

    var errorDescription: String? {
        switch self {
        case let .status(code):
            return "キーチェーンへの保存に失敗しました（コード \(code)）。"
        }
    }
}

/// iOS のキーチェーンに保存する。端末の外には出ず、バックアップ復元でも他の端末には引き継がれない。
struct KeychainSecretStore: SecretStore {
    private let service: String

    init(service: String = Bundle.main.bundleIdentifier ?? "MovieLLM") {
        self.service = service
    }

    private func baseQuery(_ account: SecretAccount) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account.rawValue,
        ]
    }

    func read(_ account: SecretAccount) -> String? {
        var query = baseQuery(account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data
        else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func write(_ value: String, for account: SecretAccount) throws {
        let data = Data(value.utf8)
        let updateStatus = SecItemUpdate(
            baseQuery(account) as CFDictionary,
            [kSecValueData as String: data] as CFDictionary
        )
        if updateStatus == errSecSuccess { return }
        guard updateStatus == errSecItemNotFound else { throw KeychainError.status(updateStatus) }

        var addQuery = baseQuery(account)
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        guard addStatus == errSecSuccess else { throw KeychainError.status(addStatus) }
    }

    func delete(_ account: SecretAccount) {
        SecItemDelete(baseQuery(account) as CFDictionary)
    }
}

/// テストやプレビュー用。メモリ上にだけ持つ。
final class InMemorySecretStore: SecretStore, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [SecretAccount: String]

    init(_ values: [SecretAccount: String] = [:]) {
        self.values = values
    }

    func read(_ account: SecretAccount) -> String? {
        lock.lock(); defer { lock.unlock() }
        return values[account]
    }

    func write(_ value: String, for account: SecretAccount) throws {
        lock.lock(); defer { lock.unlock() }
        values[account] = value
    }

    func delete(_ account: SecretAccount) {
        lock.lock(); defer { lock.unlock() }
        values[account] = nil
    }
}
