@testable import DockerCore
import Foundation
import Testing

private final class RecordingKeychainStore: KeychainStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [UUID: ServerCredentials] = [:]
    private(set) var saveCalls = 0
    private(set) var loadCalls = 0
    private(set) var deleteCalls = 0

    func save(_ credentials: ServerCredentials, for serverId: UUID) throws {
        lock.lock()
        defer { lock.unlock() }
        saveCalls += 1
        entries[serverId] = credentials
    }

    func load(for serverId: UUID) throws -> ServerCredentials? {
        lock.lock()
        defer { lock.unlock() }
        loadCalls += 1
        return entries[serverId]
    }

    func delete(for serverId: UUID) throws {
        lock.lock()
        defer { lock.unlock() }
        deleteCalls += 1
        entries.removeValue(forKey: serverId)
    }

    func rawEntry(for serverId: UUID) -> ServerCredentials? {
        lock.lock()
        defer { lock.unlock() }
        return entries[serverId]
    }

    func counts() -> (save: Int, load: Int, delete: Int) {
        lock.lock()
        defer { lock.unlock() }
        return (saveCalls, loadCalls, deleteCalls)
    }

    func resetCounts() {
        lock.lock()
        defer { lock.unlock() }
        saveCalls = 0
        loadCalls = 0
        deleteCalls = 0
    }
}

private struct StoreFixture {
    let store: ServerStore
    let defaults: UserDefaults
    let suiteName: String
    let keychain: RecordingKeychainStore

    init(credentialLockURL: URL? = nil) throws {
        let suiteName = "test.dinghy.serverstore.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let keychain = RecordingKeychainStore()
        self.suiteName = suiteName
        self.defaults = defaults
        self.keychain = keychain
        self.store = ServerStore(defaults: defaults, keychain: keychain, credentialLockURL: credentialLockURL)
    }

    func cleanup() {
        defaults.removePersistentDomain(forName: suiteName)
    }
}

@Test func isolatesCredentialsInKeychainWithoutLeakingIntoDefaults() throws {
    let fixture = try StoreFixture()
    defer { fixture.cleanup() }

    let profile = ServerProfile(
        name: "NAS",
        backendType: .portainer,
        baseURL: "https://nas.example.com:9443",
        authMethod: .apiKey
    )
    let creds = ServerCredentials(
        apiKey: "synthetic-api-key",
        password: "synthetic-password",
        customHeaders: ["X-Test-Secret": "synthetic-header-secret"]
    )
    let saved = try fixture.store.saveServer(profile, credentials: creds)

    #expect(saved.credentialRevision != nil)
    #expect(fixture.store.loadServers() == [saved])
    #expect(try fixture.store.loadCredentials(for: saved.id) == creds)
    #expect(try fixture.store.loadCredentials(for: saved) == creds)

    let rawDefaults = fixture.defaults.dictionaryRepresentation().description
    #expect(!rawDefaults.contains("synthetic-api-key"))
    #expect(!rawDefaults.contains("synthetic-password"))
    #expect(!rawDefaults.contains("synthetic-header-secret"))

    let rawData = try #require(fixture.defaults.data(forKey: "dinghy.servers.v1"))
    let rawJSON = String(decoding: rawData, as: UTF8.self)
    #expect(!rawJSON.contains("synthetic-api-key"))
    #expect(!rawJSON.contains("synthetic-header-secret"))
}

@Test func decodesLegacyServersJSONWithoutAcceptedCertificate() throws {
    let fixture = try StoreFixture()
    defer { fixture.cleanup() }

    let id = try #require(UUID(uuidString: "F1B76155-A12D-472F-98DC-056317C0DA13"))
    let revision = try #require(UUID(uuidString: "22222222-2222-2222-2222-222222222222"))
    let json = #"""
    [
      {
        "id": "F1B76155-A12D-472F-98DC-056317C0DA13",
        "name": "Legacy",
        "credentialRevision": "22222222-2222-2222-2222-222222222222",
        "backendType": "portainer",
        "baseURL": "https://legacy.example.com",
        "authMethod": "apiKey",
        "allowInsecureTLS": true,
        "customHeaderNames": ["X-Example"],
        "isDemo": false
      }
    ]
    """#
    fixture.defaults.set(Data(json.utf8), forKey: "dinghy.servers.v1")

    let servers = fixture.store.loadServers()
    #expect(servers.count == 1)
    let server = try #require(servers.first)
    #expect(server.id == id)
    #expect(server.credentialRevision == revision)
    #expect(server.name == "Legacy")
    #expect(server.acceptedCertificate == nil)
    #expect(server.customHeaderNames == ["X-Example"])
}

@Test func dropsUnusableCertificatePinsAndDoesNotReviveThem() throws {
    let fixture = try StoreFixture()
    defer { fixture.cleanup() }

    let pin = try #require(ServerCertificate(
        host: "example.com",
        port: 443,
        sha256: String(repeating: "a", count: 64)
    ))
    let original = ServerProfile(
        name: "Pinned",
        backendType: .portainer,
        baseURL: "https://example.com",
        allowInsecureTLS: true,
        acceptedCertificate: pin
    )
    let saved = try fixture.store.saveServer(original, credentials: nil)
    #expect(saved.acceptedCertificate == pin)

    var changedURL = saved
    changedURL.baseURL = "https://other.example.com"
    let afterURLChange = try fixture.store.saveServer(changedURL, credentials: nil)
    #expect(afterURLChange.acceptedCertificate == nil)

    var revertedURL = afterURLChange
    revertedURL.baseURL = "https://example.com"
    let afterRevert = try fixture.store.saveServer(revertedURL, credentials: nil)
    #expect(afterRevert.acceptedCertificate == nil)

    var repinned = afterRevert
    repinned.acceptedCertificate = pin
    let savedRepinned = try fixture.store.saveServer(repinned, credentials: nil)
    #expect(savedRepinned.acceptedCertificate == pin)

    var disabledTLS = savedRepinned
    disabledTLS.allowInsecureTLS = false
    let afterTLSChange = try fixture.store.saveServer(disabledTLS, credentials: nil)
    #expect(afterTLSChange.acceptedCertificate == nil)
}

@Test func rotatesCredentialRevisionRejectsStaleProfilesAndStripsRevision() throws {
    let fixture = try StoreFixture()
    defer { fixture.cleanup() }

    let initial = ServerProfile(
        name: "Primary",
        backendType: .portainer,
        baseURL: "https://primary.example.com",
        authMethod: .apiKey
    )
    let first = try fixture.store.saveServer(
        initial,
        credentials: ServerCredentials(apiKey: "synthetic-api-key-1")
    )
    let firstRevision = try #require(first.credentialRevision)
    #expect(fixture.keychain.rawEntry(for: first.id)?.revision == firstRevision)

    let loadedFirst = try #require(try fixture.store.loadCredentials(for: first))
    #expect(loadedFirst.apiKey == "synthetic-api-key-1")
    #expect(loadedFirst.revision == nil)

    let second = try fixture.store.saveCredentials(
        ServerCredentials(apiKey: "synthetic-api-key-2"),
        for: first.id
    )
    let secondRevision = try #require(second.credentialRevision)
    #expect(secondRevision != firstRevision)
    #expect(fixture.keychain.rawEntry(for: first.id)?.revision == secondRevision)

    #expect(throws: ServerStoreError.configurationChanged) {
        try fixture.store.loadCredentials(for: first)
    }

    let loadedSecond = try #require(try fixture.store.loadCredentials(for: second))
    #expect(loadedSecond.apiKey == "synthetic-api-key-2")
    #expect(loadedSecond.revision == nil)

    #expect(throws: ServerStoreError.serverNotFound) {
        try fixture.store.saveCredentials(
            ServerCredentials(apiKey: "synthetic-api-key-missing"),
            for: UUID()
        )
    }
}

@Test func persistJWTUpdatesOnlyCurrentNonDemoProfile() throws {
    let fixture = try StoreFixture()
    defer { fixture.cleanup() }

    let initial = ServerProfile(
        name: "Auth",
        backendType: .portainer,
        baseURL: "https://auth.example.com",
        authMethod: .usernamePassword
    )
    let first = try fixture.store.saveServer(
        initial,
        credentials: ServerCredentials(username: "demo-user", password: "synthetic-password")
    )
    let firstRevision = try #require(first.credentialRevision)

    try fixture.store.persistJWT("synthetic-jwt-1", for: first)
    #expect(try fixture.store.loadCredentials(for: first)?.jwtToken == "synthetic-jwt-1")
    #expect(fixture.store.loadServers().first?.credentialRevision == firstRevision)

    // Display-name rename preserves connection currency, so JWT persistence still succeeds.
    var renamed = first
    renamed.name = "Auth Renamed"
    let savedRenamed = try fixture.store.saveServer(renamed, credentials: nil)
    #expect(savedRenamed.credentialRevision == firstRevision)
    try fixture.store.persistJWT("synthetic-jwt-after-rename", for: first)
    #expect(try fixture.store.loadCredentials(for: savedRenamed)?.jwtToken == "synthetic-jwt-after-rename")

    // Changing baseURL without rotating credentials blocks writes from the old profile.
    var moved = savedRenamed
    moved.baseURL = "https://moved.example.com"
    let savedMoved = try fixture.store.saveServer(moved, credentials: nil)
    #expect(savedMoved.credentialRevision == firstRevision)
    try fixture.store.persistJWT("synthetic-jwt-stale-url", for: savedRenamed)
    #expect(try fixture.store.loadCredentials(for: savedMoved)?.jwtToken == "synthetic-jwt-after-rename")

    // Changing TLS settings without rotating credentials blocks writes from the old profile.
    var insecure = savedMoved
    insecure.allowInsecureTLS = true
    let savedInsecure = try fixture.store.saveServer(insecure, credentials: nil)
    try fixture.store.persistJWT("synthetic-jwt-stale-tls", for: savedMoved)
    #expect(try fixture.store.loadCredentials(for: savedInsecure)?.jwtToken == "synthetic-jwt-after-rename")

    // Rotating credentials blocks writes carrying the obsolete revision.
    let rotated = try fixture.store.saveCredentials(
        ServerCredentials(username: "demo-user", password: "synthetic-password-2"),
        for: savedInsecure.id
    )
    try fixture.store.persistJWT("synthetic-jwt-obsolete-rev", for: savedInsecure)
    #expect(try fixture.store.loadCredentials(for: rotated)?.jwtToken == nil)

    // Deleted profiles ignore late JWT writes.
    try fixture.store.deleteServer(id: rotated.id)
    try fixture.store.persistJWT("synthetic-jwt-deleted", for: rotated)
    #expect(try fixture.store.loadCredentials(for: rotated.id) == nil)

    // Demo profiles never write JWTs to Keychain.
    let demo = try fixture.store.saveServer(
        ServerProfile(name: "Demo", backendType: .portainer, baseURL: "https://demo.example.com", isDemo: true),
        credentials: nil
    )
    fixture.keychain.resetCounts()
    try fixture.store.persistJWT("synthetic-jwt-demo", for: demo)
    let demoCounts = fixture.keychain.counts()
    #expect(demoCounts.save == 0)
    #expect(demoCounts.load == 0)
}

@Test func isConnectionCurrentTracksSecurityFieldsOnly() throws {
    let fixture = try StoreFixture()
    defer { fixture.cleanup() }

    let pin = try #require(ServerCertificate(
        host: "node.example.com",
        port: 443,
        sha256: String(repeating: "b", count: 64)
    ))
    let original = try fixture.store.saveServer(
        ServerProfile(
            name: "Node",
            backendType: .portainer,
            baseURL: "https://node.example.com",
            authMethod: .apiKey,
            allowInsecureTLS: true,
            acceptedCertificate: pin
        ),
        credentials: ServerCredentials(apiKey: "synthetic-api-key")
    )
    #expect(fixture.store.isConnectionCurrent(original))

    // Non-security edit keeps connection current.
    var renamed = original
    renamed.name = "Node 2"
    let savedRenamed = try fixture.store.saveServer(renamed, credentials: nil)
    #expect(fixture.store.isConnectionCurrent(original))
    #expect(fixture.store.isConnectionCurrent(savedRenamed))

    // Credential rotation invalidates prior snapshot.
    let rotated = try fixture.store.saveCredentials(
        ServerCredentials(apiKey: "synthetic-api-key-2"),
        for: savedRenamed.id
    )
    #expect(!fixture.store.isConnectionCurrent(savedRenamed))
    #expect(fixture.store.isConnectionCurrent(rotated))

    // baseURL change.
    var moved = rotated
    moved.baseURL = "https://other.example.com"
    let savedMoved = try fixture.store.saveServer(moved, credentials: nil)
    #expect(!fixture.store.isConnectionCurrent(rotated))

    // backendType change.
    var changedBackend = savedMoved
    changedBackend.backendType = .dockge
    let savedBackend = try fixture.store.saveServer(changedBackend, credentials: nil)
    #expect(!fixture.store.isConnectionCurrent(savedMoved))

    // authMethod change.
    var changedAuth = savedBackend
    changedAuth.authMethod = .usernamePassword
    let savedAuth = try fixture.store.saveServer(changedAuth, credentials: nil)
    #expect(!fixture.store.isConnectionCurrent(savedBackend))

    // acceptedCertificate change.
    let otherPin = try #require(ServerCertificate(
        host: "other.example.com",
        port: 443,
        sha256: String(repeating: "c", count: 64)
    ))
    var pinned = savedAuth
    pinned.acceptedCertificate = otherPin
    let savedPinned = try fixture.store.saveServer(pinned, credentials: nil)
    #expect(!fixture.store.isConnectionCurrent(savedAuth))

    // allowInsecureTLS change.
    var tightenedTLS = savedPinned
    tightenedTLS.allowInsecureTLS = false
    let savedTightened = try fixture.store.saveServer(tightenedTLS, credentials: nil)
    #expect(!fixture.store.isConnectionCurrent(savedPinned))

    // Deletion invalidates connection.
    try fixture.store.deleteServer(id: savedTightened.id)
    #expect(!fixture.store.isConnectionCurrent(savedTightened))
}

@Test func isolatesDemoProfilesFromKeychainAndCleansUpConversion() throws {
    let fixture = try StoreFixture()
    defer { fixture.cleanup() }

    let demo = ServerProfile(
        name: "Demo",
        backendType: .portainer,
        baseURL: "https://demo.example.com",
        isDemo: true
    )
    let savedDemo = try fixture.store.saveServer(
        demo,
        credentials: ServerCredentials(apiKey: "synthetic-demo-key")
    )
    #expect(savedDemo.credentialRevision == nil)
    #expect(fixture.keychain.counts() == (save: 0, load: 0, delete: 0))

    #expect(try fixture.store.loadCredentials(for: savedDemo.id) == nil)
    #expect(try fixture.store.loadCredentials(for: savedDemo) == nil)
    #expect(fixture.keychain.counts() == (save: 0, load: 0, delete: 0))

    try fixture.store.deleteServer(id: savedDemo.id)
    #expect(fixture.keychain.counts() == (save: 0, load: 0, delete: 0))

    // Converting an existing non-demo server to demo clears revision and deletes old Keychain item.
    let live = try fixture.store.saveServer(
        ServerProfile(name: "Live", backendType: .portainer, baseURL: "https://live.example.com"),
        credentials: ServerCredentials(apiKey: "synthetic-live-key")
    )
    #expect(live.credentialRevision != nil)
    #expect(fixture.keychain.rawEntry(for: live.id) != nil)

    fixture.keychain.resetCounts()
    var converted = live
    converted.isDemo = true
    let savedConverted = try fixture.store.saveServer(
        converted,
        credentials: ServerCredentials(apiKey: "synthetic-should-not-save")
    )
    #expect(savedConverted.isDemo)
    #expect(savedConverted.credentialRevision == nil)
    #expect(fixture.keychain.rawEntry(for: live.id) == nil)
    #expect(fixture.keychain.counts() == (save: 0, load: 0, delete: 1))
}

@Test func deleteServerClearsMatchingActiveServerIdOnly() throws {
    let fixture = try StoreFixture()
    defer { fixture.cleanup() }

    let first = try fixture.store.saveServer(
        ServerProfile(name: "First", backendType: .portainer, baseURL: "https://first.example.com"),
        credentials: ServerCredentials(apiKey: "synthetic-key-1")
    )
    let second = try fixture.store.saveServer(
        ServerProfile(name: "Second", backendType: .directDocker, baseURL: "http://second.example.com:2375"),
        credentials: ServerCredentials(apiKey: "synthetic-key-2")
    )

    try fixture.store.saveActiveServerId(first.id)
    #expect(fixture.store.loadActiveServerId() == first.id)

    try fixture.store.deleteServer(id: second.id)
    #expect(fixture.store.loadActiveServerId() == first.id)
    #expect(fixture.keychain.rawEntry(for: second.id) == nil)
    #expect(fixture.keychain.rawEntry(for: first.id) != nil)

    try fixture.store.deleteServer(id: first.id)
    #expect(fixture.store.loadActiveServerId() == nil)
    #expect(fixture.keychain.rawEntry(for: first.id) == nil)
    #expect(fixture.store.loadServers().isEmpty)
}

@Test func supportsFileBackedCredentialLockWithRestrictivePermissions() throws {
    let tempDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("dinghy-lock-test-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tempDir) }

    let lockURL = tempDir.appendingPathComponent("credentials.lock")
    let fixture = try StoreFixture(credentialLockURL: lockURL)
    defer { fixture.cleanup() }

    let profile = ServerProfile(
        name: "Locked",
        backendType: .portainer,
        baseURL: "https://locked.example.com"
    )
    let saved = try fixture.store.saveServer(
        profile,
        credentials: ServerCredentials(apiKey: "synthetic-locked-key")
    )
    let loaded = try fixture.store.loadCredentials(for: saved)
    #expect(loaded?.apiKey == "synthetic-locked-key")
    #expect(FileManager.default.fileExists(atPath: lockURL.path))

    let attributes = try FileManager.default.attributesOfItem(atPath: lockURL.path)
    let permissions = try #require(attributes[.posixPermissions] as? NSNumber)
    #expect((permissions.intValue & 0o777) == 0o600)
}

@Test func corruptStoredServersNeverMutateDefaultsOrKeychain() throws {
    for invalidValue: Any in [Data("not-json".utf8), "unexpected string"] {
        let fixture = try StoreFixture()
        defer { fixture.cleanup() }
        let saved = try fixture.store.saveServer(
            ServerProfile(name: "Live", backendType: .portainer, baseURL: "https://example.com"),
            credentials: ServerCredentials(apiKey: "synthetic-key")
        )
        try fixture.store.saveActiveServerId(saved.id)
        let originalCredentials = fixture.keychain.rawEntry(for: saved.id)
        fixture.defaults.set(invalidValue, forKey: "dinghy.servers.v1")
        fixture.keychain.resetCounts()

        #expect(fixture.store.loadServers().isEmpty)
        #expect(!fixture.store.isConnectionCurrent(saved))
        #expect(throws: (any Error).self) { try fixture.store.saveServer(saved, credentials: ServerCredentials(apiKey: "replacement")) }
        #expect(throws: (any Error).self) { try fixture.store.deleteServer(id: saved.id) }
        #expect(throws: (any Error).self) { try fixture.store.loadCredentials(for: saved.id) }
        #expect(throws: (any Error).self) { try fixture.store.loadCredentials(for: saved) }
        #expect(throws: (any Error).self) { try fixture.store.saveCredentials(ServerCredentials(apiKey: "replacement"), for: saved.id) }
        #expect(throws: (any Error).self) { try fixture.store.persistJWT("token", for: saved) }

        #expect((fixture.defaults.object(forKey: "dinghy.servers.v1") as? NSObject) == (invalidValue as? NSObject))
        #expect(fixture.store.loadActiveServerId() == nil)
        #expect(fixture.defaults.string(forKey: "dinghy.activeServerId.v1") == saved.id.uuidString)
        #expect(fixture.keychain.rawEntry(for: saved.id) == originalCredentials)
        #expect(fixture.keychain.counts() == (save: 0, load: 0, delete: 0))
    }
}

@Test func demoTransitionInvalidatesConnectionWithNilRevision() throws {
    let fixture = try StoreFixture()
    defer { fixture.cleanup() }
    let live = try fixture.store.saveServer(
        ServerProfile(name: "Live", backendType: .portainer, baseURL: "https://example.com"),
        credentials: nil
    )
    #expect(live.credentialRevision == nil)
    var demo = live
    demo.isDemo = true
    let savedDemo = try fixture.store.saveServer(demo, credentials: nil)
    #expect(savedDemo.credentialRevision == nil)
    #expect(!fixture.store.isConnectionCurrent(live))
    #expect(fixture.store.isConnectionCurrent(savedDemo))
}

@Test func rejectsCredentialBearingAddressesWithoutMutation() throws {
    let fixture = try StoreFixture()
    defer { fixture.cleanup() }
    let saved = try fixture.store.saveServer(
        ServerProfile(name: "Live", backendType: .portainer, baseURL: "https://example.com"),
        credentials: ServerCredentials(apiKey: "original")
    )
    let before = fixture.defaults.data(forKey: "dinghy.servers.v1")
    let credentials = fixture.keychain.rawEntry(for: saved.id)
    fixture.keychain.resetCounts()

    for linked in [false, true] {
        var invalid = saved
        if linked {
            invalid.tugtainer = TugtainerLink(baseURL: "https://user:password@updates.example.com", hostId: 1, hostName: "Host")
        } else {
            invalid.baseURL = "https://user:password@example.com"
        }
        #expect(throws: ServerStoreError.invalidServerAddress) {
            try fixture.store.saveServer(invalid, credentials: ServerCredentials(apiKey: "replacement"))
        }
        #expect(fixture.defaults.data(forKey: "dinghy.servers.v1") == before)
        #expect(fixture.keychain.rawEntry(for: saved.id) == credentials)
        #expect(fixture.keychain.counts() == (save: 0, load: 0, delete: 0))
    }
}

@Test func refreshesLegacyJWTOnlyWithExistingMatchingCredentials() throws {
    let fixture = try StoreFixture()
    defer { fixture.cleanup() }
    let profile = try fixture.store.saveServer(
        ServerProfile(name: "Legacy", backendType: .portainer, baseURL: "https://example.com"),
        credentials: nil
    )
    try fixture.store.persistJWT("absent", for: profile)
    #expect(fixture.keychain.rawEntry(for: profile.id) == nil)
    try fixture.keychain.save(ServerCredentials(username: "legacy"), for: profile.id)
    try fixture.store.persistJWT("refreshed", for: profile)
    #expect(fixture.keychain.rawEntry(for: profile.id)?.jwtToken == "refreshed")
    #expect(fixture.keychain.rawEntry(for: profile.id)?.revision == nil)
    var stale = profile
    stale.baseURL = "https://other.example.com"
    try fixture.store.persistJWT("stale", for: stale)
    #expect(fixture.keychain.rawEntry(for: profile.id)?.jwtToken == "refreshed")
}

@Test func activeSelectionUsesSharedFileLockWithinProcess() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let lockURL = directory.appendingPathComponent("lock")
    let fixture = try StoreFixture(credentialLockURL: lockURL)
    defer { fixture.cleanup() }
    let secondDefaults = try #require(UserDefaults(suiteName: fixture.suiteName))
    let other = ServerStore(defaults: secondDefaults, keychain: fixture.keychain, credentialLockURL: lockURL)
    let first = try fixture.store.saveServer(ServerProfile(name: "First", backendType: .portainer, baseURL: "https://first.example.com"), credentials: nil)
    let second = try fixture.store.saveServer(ServerProfile(name: "Second", backendType: .portainer, baseURL: "https://second.example.com"), credentials: nil)
    try fixture.store.saveActiveServerId(first.id)
    try other.deleteServer(id: first.id)
    #expect(fixture.store.loadActiveServerId() == nil)
    try other.saveActiveServerId(second.id)
    #expect(throws: ServerStoreError.serverNotFound) {
        try fixture.store.saveActiveServerId(first.id)
    }
    #expect(other.loadActiveServerId() == second.id)

    let invalidLock = directory.appendingPathComponent("missing/lock")
    let inaccessible = ServerStore(defaults: fixture.defaults, keychain: fixture.keychain, credentialLockURL: invalidLock)
    #expect(throws: (any Error).self) { try inaccessible.saveActiveServerId(nil) }
    #expect(other.loadActiveServerId() == second.id)
}

@Test func acceptsLegacyDemoWithoutAddress() throws {
    let fixture = try StoreFixture()
    defer { fixture.cleanup() }
    let demo = ServerProfile(name: "Demo", backendType: .demo, baseURL: "", isDemo: true)
    #expect(try fixture.store.saveServer(demo, credentials: nil) == demo)
}

@Test func ignoresSelectionWhenProfileIsNoLongerVisible() throws {
    let fixture = try StoreFixture()
    defer { fixture.cleanup() }
    let id = UUID()
    fixture.defaults.set(id.uuidString, forKey: "dinghy.activeServerId.v1")
    #expect(fixture.store.loadActiveServerId() == nil)
}
