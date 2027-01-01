@testable import DockerCore
import Foundation
import Security
import Testing

private struct StubSecurity: KeychainSecurity {
    typealias Query = [String: Any]
    var onUpdate: @Sendable (Query, Query) -> OSStatus = { _, _ in errSecItemNotFound }
    var onAdd: @Sendable (Query) -> OSStatus = { _ in errSecParam }
    var onCopy: @Sendable (Query) -> (OSStatus, AnyObject?) = { _ in (errSecParam, nil) }
    var onDelete: @Sendable (Query) -> OSStatus = { _ in errSecParam }

    func update(_ query: Query, attributes: Query) -> OSStatus { onUpdate(query, attributes) }
    func add(_ query: Query) -> OSStatus { onAdd(query) }
    func copy(_ query: Query) -> (OSStatus, AnyObject?) { onCopy(query) }
    func delete(_ query: Query) -> OSStatus { onDelete(query) }
}

private func checkIdentity(_ query: StubSecurity.Query, id: UUID, group: String? = nil) {
    #expect(query[kSecClass as String] as? String == kSecClassGenericPassword as String)
    #expect(query[kSecAttrService as String] as? String == "fixture")
    #expect(query[kSecAttrAccount as String] as? String == id.uuidString)
    #expect(query[kSecAttrAccessGroup as String] as? String == group)
}

@Test func addsMissingItemWithSameIdentityAndProtection() throws {
    let id = UUID()
    let credentials = ServerCredentials(apiKey: "fixture")
    let stub = StubSecurity(onUpdate: { query, attributes in
        checkIdentity(query, id: id, group: "group")
        #expect(query[kSecValueData as String] == nil)
        #expect(attributes[kSecAttrAccessible as String] as? String == kSecAttrAccessibleAfterFirstUnlock as String)
        #expect(attributes[kSecValueData as String] is Data)
        return errSecItemNotFound
    }, onAdd: { query in
        checkIdentity(query, id: id, group: "group")
        #expect(query[kSecAttrAccessible as String] as? String == kSecAttrAccessibleAfterFirstUnlock as String)
        let data = query[kSecValueData as String] as? Data
        #expect(data.flatMap { try? JSONDecoder().decode(ServerCredentials.self, from: $0) } == credentials)
        return errSecSuccess
    })
    try KeychainStore(service: "fixture", accessGroup: "group", security: stub).save(credentials, for: id)
}

@Test func updatesWithoutAddingUnlessMissing() throws {
    let id = UUID()
    let existing = StubSecurity(onUpdate: { _, _ in errSecSuccess })
    try KeychainStore(service: "fixture", security: existing).save(.empty, for: id)
    let denied = StubSecurity(onUpdate: { _, _ in errSecAuthFailed })
    #expect(throws: KeychainStoreError.status(errSecAuthFailed)) {
        try KeychainStore(service: "fixture", security: denied).save(.empty, for: id)
    }
    let duplicate = StubSecurity(onAdd: { _ in errSecDuplicateItem })
    #expect(throws: KeychainStoreError.status(errSecDuplicateItem)) {
        try KeychainStore(service: "fixture", security: duplicate).save(.empty, for: id)
    }
}

@Test func readsOneLegacyRecord() throws {
    let id = UUID()
    let stub = StubSecurity(onCopy: { query in
        checkIdentity(query, id: id)
        #expect(query[kSecReturnData as String] as? Bool == true)
        #expect(query[kSecMatchLimit as String] as? String == kSecMatchLimitOne as String)
        return (errSecSuccess, Data(#"{"customHeaders":{},"apiKey":"fixture"}"#.utf8) as NSData)
    })
    let store = KeychainStore(service: "fixture", security: stub)
    #expect(try store.load(for: id) == ServerCredentials(apiKey: "fixture"))
}

@Test func onlyMissingRecordsReturnNil() throws {
    let id = UUID()
    func load(_ status: OSStatus, _ data: Data? = nil) throws -> ServerCredentials? {
        let stub = StubSecurity(onCopy: { _ in (status, data as NSData?) })
        return try KeychainStore(service: "fixture", security: stub).load(for: id)
    }
    #expect(try load(errSecItemNotFound) == nil)
    #expect(throws: KeychainStoreError.status(errSecAuthFailed)) { try load(errSecAuthFailed) }
    #expect(throws: KeychainStoreError.malformedData) { try load(errSecSuccess) }
    #expect(throws: DecodingError.self) { try load(errSecSuccess, Data("bad".utf8)) }
}

@Test func deleteIsIdempotentAndReportsFailures() throws {
    let id = UUID()
    for status in [errSecSuccess, errSecItemNotFound] {
        let stub = StubSecurity(onDelete: { query in
            checkIdentity(query, id: id)
            return status
        })
        try KeychainStore(service: "fixture", security: stub).delete(for: id)
    }
    let denied = StubSecurity(onDelete: { _ in errSecAuthFailed })
    #expect(throws: KeychainStoreError.status(errSecAuthFailed)) {
        try KeychainStore(service: "fixture", security: denied).delete(for: id)
    }
}
