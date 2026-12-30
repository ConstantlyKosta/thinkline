import Foundation
#if canImport(Security)
import Security
#endif

public enum APIKeyAccount {
    /// The cloud OpenAI-compatible key. LM Studio does not use a key.
    public static let cloud = "openai-compatible"
}

public protocol APIKeyStore: Sendable {
    func save(_ key: String, account: String) throws
    func load(account: String) throws -> String?
    func delete(account: String) throws
}

/// In-memory stand-in used by tests. The Mac app uses the Keychain.
public final class MemoryAPIKeyStore: APIKeyStore, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: String] = [:]

    public init() {}

    public func save(_ key: String, account: String) throws {
        lock.lock()
        values[account] = key
        lock.unlock()
    }

    public func load(account: String) throws -> String? {
        lock.lock()
        defer { lock.unlock() }
        return values[account]
    }

    public func delete(account: String) throws {
        lock.lock()
        values.removeValue(forKey: account)
        lock.unlock()
    }
}

#if canImport(Security)
public struct KeychainAPIKeyStore: APIKeyStore, Sendable {
    public var service: String

    public init(service: String = "app.thinkline.core.ai") {
        self.service = service
    }

    public func save(_ key: String, account: String) throws {
        try delete(account: account)
        var query = baseQuery(account: account)
        query[kSecValueData as String] = Data(key.utf8)
        query[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw KeychainStoreError(status: status)
        }
    }

    public func load(account: String) throws -> String? {
        var query = baseQuery(account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess else {
            throw KeychainStoreError(status: status)
        }
        guard let data = item as? Data, let key = String(data: data, encoding: .utf8) else {
            throw KeychainStoreError(status: errSecDecode)
        }
        return key
    }

    public func delete(account: String) throws {
        let status = SecItemDelete(baseQuery(account: account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainStoreError(status: status)
        }
    }

    private func baseQuery(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }
}

public struct KeychainStoreError: Error, Equatable, Sendable {
    public var status: OSStatus

    public init(status: OSStatus) {
        self.status = status
    }
}
#endif
