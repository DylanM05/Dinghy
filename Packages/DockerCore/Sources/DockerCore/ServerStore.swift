import Darwin
import Foundation

/// Errors thrown by `ServerStore` when a stored profile is missing or no longer matches the caller's snapshot.
public enum ServerStoreError: Error, Equatable, Sendable {
    case configurationChanged
    case serverNotFound
    case invalidStoredServers
    case invalidServerAddress
}

/// Persists server profiles in `UserDefaults` and keeps secrets in the Keychain behind rotating revisions.
public final class ServerStore: @unchecked Sendable {
    private enum Keys {
        static let servers = "dinghy.servers.v1"
        static let activeServerId = "dinghy.activeServerId.v1"
    }

    private let defaults: UserDefaults
    private let keychain: any KeychainStoring
    private let lock = NSLock()
    private let credentialLockURL: URL?
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(
        defaults: UserDefaults = .standard,
        keychain: any KeychainStoring = KeychainStore(),
        credentialLockURL: URL? = nil
    ) {
        self.defaults = defaults
        self.keychain = keychain
        self.credentialLockURL = credentialLockURL
        self.encoder = JSONEncoder()
        self.encoder.dateEncodingStrategy = .iso8601
        self.decoder = JSONDecoder()
        self.decoder.dateDecodingStrategy = .iso8601
    }

    public func loadServers() -> [ServerProfile] {
        lock.lock()
        defer { lock.unlock() }
        return (try? loadStoredServers()) ?? []
    }

    /// Saves a server profile and optionally rotates its Keychain credentials.
    ///
    /// Unusable certificate pins are dropped before persistence. Demo profiles never read from
    /// or write to Keychain, and converting a non-demo profile to demo deletes its old Keychain item.
    @discardableResult
    public func saveServer(_ profile: ServerProfile, credentials: ServerCredentials?) throws -> ServerProfile {
        try withCredentialLock {
            let servers = try loadStoredServers()
            return try unlockedSaveServer(profile, credentials: credentials, servers: servers)
        }
    }

    /// Deletes a server profile, removes non-demo Keychain credentials, and clears the active server ID if it matches.
    public func deleteServer(id: UUID) throws {
        try withCredentialLock {
            var servers = try loadStoredServers()
            let existing = servers.first(where: { $0.id == id })
            servers.removeAll { $0.id == id }
            let data = try encoder.encode(servers)
            if existing?.isDemo != true {
                try keychain.delete(for: id)
            }
            defaults.set(data, forKey: Keys.servers)
            if let raw = defaults.string(forKey: Keys.activeServerId), UUID(uuidString: raw) == id {
                defaults.removeObject(forKey: Keys.activeServerId)
            }
        }
    }

    /// Loads credentials for the stored profile matching `serverId`, or `nil` if no profile exists.
    public func loadCredentials(for serverId: UUID) throws -> ServerCredentials? {
        try withCredentialLock {
            let servers = try loadStoredServers()
            guard let server = servers.first(where: { $0.id == serverId }) else { return nil }
            return try unlockedLoadCredentials(for: server, in: servers)
        }
    }

    /// Loads credentials only if `server` matches the stored profile and its credential revision.
    public func loadCredentials(for server: ServerProfile) throws -> ServerCredentials? {
        try withCredentialLock {
            let servers = try loadStoredServers()
            return try unlockedLoadCredentials(for: server, in: servers)
        }
    }

    /// Replaces credentials for an existing server profile and rotates its `credentialRevision`.
    @discardableResult
    public func saveCredentials(_ credentials: ServerCredentials, for serverId: UUID) throws -> ServerProfile {
        try withCredentialLock {
            let servers = try loadStoredServers()
            guard let profile = servers.first(where: { $0.id == serverId }) else {
                throw ServerStoreError.serverNotFound
            }
            return try unlockedSaveServer(profile, credentials: credentials, servers: servers)
        }
    }

    /// Updates the stored JWT for `profile` without rotating `credentialRevision` if the connection is still current.
    public func persistJWT(_ token: String, for profile: ServerProfile) throws {
        try withCredentialLock {
            let servers = try loadStoredServers()
            guard !profile.isDemo else { return }
            guard unlockedIsConnectionCurrent(profile, in: servers) else { return }
            guard var current = try keychain.load(for: profile.id),
                  current.revision == profile.credentialRevision else { return }
            current.jwtToken = token
            try keychain.save(current, for: profile.id)
        }
    }

    /// Returns `true` when the stored profile still matches `profile`'s connection and security fields.
    public func isConnectionCurrent(_ profile: ServerProfile) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let servers = (try? loadStoredServers()) ?? []
        return unlockedIsConnectionCurrent(profile, in: servers)
    }

    public func loadActiveServerId() -> UUID? {
        lock.lock()
        defer { lock.unlock() }
        guard let raw = defaults.string(forKey: Keys.activeServerId),
              let id = UUID(uuidString: raw),
              let servers = try? loadStoredServers(),
              servers.contains(where: { $0.id == id }) else { return nil }
        return id
    }

    public func saveActiveServerId(_ id: UUID?) throws {
        try withCredentialLock {
            if let id {
                guard try loadStoredServers().contains(where: { $0.id == id }) else {
                    throw ServerStoreError.serverNotFound
                }
                defaults.set(id.uuidString, forKey: Keys.activeServerId)
            } else {
                defaults.removeObject(forKey: Keys.activeServerId)
            }
        }
    }

    // MARK: - Private

    // Serialize edits, deletion, reads, and JWT writes in-process and optionally across processes.
    private func withCredentialLock<T>(_ body: () throws -> T) throws -> T {
        lock.lock()
        defer { lock.unlock() }
        guard let url = credentialLockURL else { return try body() }
        let fd = open(url.path, O_CREAT | O_RDWR, 0o600)
        guard fd >= 0 else { throw POSIXError(.EIO) }
        defer { close(fd) }
        guard flock(fd, LOCK_EX) == 0 else { throw POSIXError(.EIO) }
        return try body()
    }

    private func unlockedSaveServer(
        _ profile: ServerProfile,
        credentials: ServerCredentials?,
        servers existingServers: [ServerProfile]
    ) throws -> ServerProfile {
        guard (profile.isDemo && profile.baseURL.isEmpty) || ServerAddress(profile.baseURL) != nil,
              profile.tugtainer.map({ ServerAddress($0.baseURL) != nil }) ?? true else {
            throw ServerStoreError.invalidServerAddress
        }
        var servers = existingServers
        var saved = profile
        saved.dropUnusableCertificates()
        let existingIndex = servers.firstIndex(where: { $0.id == saved.id })
        let existing = existingIndex.map { servers[$0] }

        var credentialsToSave: ServerCredentials?
        var shouldDeleteExistingCredentials = false

        if saved.isDemo {
            saved.credentialRevision = nil
            if let existing, !existing.isDemo {
                shouldDeleteExistingCredentials = true
            }
        } else if var credentials {
            let revision = UUID()
            credentials.revision = revision
            saved.credentialRevision = revision
            credentialsToSave = credentials
        } else {
            saved.credentialRevision = existing?.credentialRevision
        }

        if let existingIndex {
            servers[existingIndex] = saved
        } else {
            servers.append(saved)
        }

        let data = try encoder.encode(servers)
        if shouldDeleteExistingCredentials {
            try keychain.delete(for: saved.id)
        }
        if let credentialsToSave {
            try keychain.save(credentialsToSave, for: saved.id)
        }
        defaults.set(data, forKey: Keys.servers)
        return saved
    }

    private func unlockedLoadCredentials(
        for server: ServerProfile,
        in servers: [ServerProfile]
    ) throws -> ServerCredentials? {
        guard servers.contains(server) else {
            throw ServerStoreError.configurationChanged
        }
        if server.isDemo {
            guard server.credentialRevision == nil else {
                throw ServerStoreError.configurationChanged
            }
            return nil
        }
        let stored = try keychain.load(for: server.id)
        guard stored?.revision == server.credentialRevision else {
            throw ServerStoreError.configurationChanged
        }
        var credentials = stored
        credentials?.revision = nil
        return credentials
    }

    private func unlockedIsConnectionCurrent(
        _ profile: ServerProfile,
        in servers: [ServerProfile]
    ) -> Bool {
        guard let saved = servers.first(where: { $0.id == profile.id }) else { return false }
        return saved.isDemo == profile.isDemo
            && saved.credentialRevision == profile.credentialRevision
            && saved.baseURL == profile.baseURL
            && saved.backendType == profile.backendType
            && saved.authMethod == profile.authMethod
            && saved.allowInsecureTLS == profile.allowInsecureTLS
            && saved.acceptedCertificate == profile.acceptedCertificate
    }

    private func loadStoredServers() throws -> [ServerProfile] {
        guard let value = defaults.object(forKey: Keys.servers) else { return [] }
        guard let data = value as? Data else { throw ServerStoreError.invalidStoredServers }
        return try decoder.decode([ServerProfile].self, from: data)
    }
}
