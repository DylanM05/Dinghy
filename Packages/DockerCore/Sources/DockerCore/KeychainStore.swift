import Foundation
import Security

public protocol KeychainStoring: Sendable {
    func save(_ credentials: ServerCredentials, for serverId: UUID) throws
    func load(for serverId: UUID) throws -> ServerCredentials?
    func delete(for serverId: UUID) throws
}

public enum KeychainStoreError: Error, Equatable {
    case status(OSStatus)
    case malformedData
}

protocol KeychainSecurity: Sendable {
    func update(_ query: [String: Any], attributes: [String: Any]) -> OSStatus
    func add(_ query: [String: Any]) -> OSStatus
    func copy(_ query: [String: Any]) -> (OSStatus, AnyObject?)
    func delete(_ query: [String: Any]) -> OSStatus
}

private struct SystemKeychainSecurity: KeychainSecurity {
    func update(_ query: [String: Any], attributes: [String: Any]) -> OSStatus {
        SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
    }

    func add(_ query: [String: Any]) -> OSStatus { SecItemAdd(query as CFDictionary, nil) }

    func copy(_ query: [String: Any]) -> (OSStatus, AnyObject?) {
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        return (status, result)
    }

    func delete(_ query: [String: Any]) -> OSStatus { SecItemDelete(query as CFDictionary) }
}

public struct KeychainStore: KeychainStoring {
    private let service: String
    private let accessGroup: String?
    private let security: any KeychainSecurity

    public init(service: String = "com.dylanmcmullen.dinghy.credentials", accessGroup: String? = nil) {
        self.init(service: service, accessGroup: accessGroup, security: SystemKeychainSecurity())
    }

    init(service: String, accessGroup: String? = nil, security: any KeychainSecurity) {
        self.service = service
        self.accessGroup = accessGroup
        self.security = security
    }

    public func save(_ credentials: ServerCredentials, for serverId: UUID) throws {
        let data = try JSONEncoder().encode(credentials)
        let query = baseQuery(for: serverId)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]
        let status = security.update(query, attributes: attributes)
        if status == errSecSuccess { return }
        guard status == errSecItemNotFound else { throw KeychainStoreError.status(status) }
        let addQuery = query.merging(attributes) { _, new in new }
        let addStatus = security.add(addQuery)
        guard addStatus == errSecSuccess else { throw KeychainStoreError.status(addStatus) }
    }

    public func load(for serverId: UUID) throws -> ServerCredentials? {
        var query = baseQuery(for: serverId)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        let (status, result) = security.copy(query)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw KeychainStoreError.status(status) }
        guard let data = result as? Data else { throw KeychainStoreError.malformedData }
        return try JSONDecoder().decode(ServerCredentials.self, from: data)
    }

    public func delete(for serverId: UUID) throws {
        let status = security.delete(baseQuery(for: serverId))
        guard status == errSecSuccess || status == errSecItemNotFound else { throw KeychainStoreError.status(status) }
    }

    private func baseQuery(for serverId: UUID) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: serverId.uuidString
        ]
        if let accessGroup, !accessGroup.isEmpty { query[kSecAttrAccessGroup as String] = accessGroup }
        return query
    }
}
