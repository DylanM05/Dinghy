import Foundation

public struct TugtainerLink: Codable, Hashable, Sendable {
    public var baseURL: String
    public var hostId: Int
    public var hostName: String
    /// Allows certificate review without bypassing TLS validation.
    public var allowInsecureTLS: Bool
    public var acceptedCertificate: ServerCertificate?
    public var environmentId: String?

    public init(
        baseURL: String,
        hostId: Int,
        hostName: String,
        allowInsecureTLS: Bool = false,
        acceptedCertificate: ServerCertificate? = nil,
        environmentId: String? = nil
    ) {
        self.baseURL = baseURL
        self.hostId = hostId
        self.hostName = hostName
        self.allowInsecureTLS = allowInsecureTLS
        self.acceptedCertificate = acceptedCertificate
        self.environmentId = environmentId
    }

    mutating func dropUnusableCertificate() {
        acceptedCertificate = acceptedCertificate?.retained(for: baseURL, allowed: allowInsecureTLS)
    }

    public func covers(environment: String, backend: ServerBackendType) -> Bool {
        backend == .directDocker ? environment == "default" : environmentId == environment
    }
}

public struct ServerProfile: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public internal(set) var credentialRevision: UUID?
    public var name: String
    public var backendType: ServerBackendType
    public var baseURL: String
    public var authMethod: AuthMethod
    /// Allows certificate review without bypassing TLS validation.
    public var allowInsecureTLS: Bool
    public var acceptedCertificate: ServerCertificate?
    public var customHeaderNames: [String]
    public var defaultEnvironmentId: String?
    public var isDemo: Bool
    public var tugtainer: TugtainerLink?

    public init(
        id: UUID = UUID(),
        name: String,
        backendType: ServerBackendType,
        baseURL: String,
        authMethod: AuthMethod? = nil,
        allowInsecureTLS: Bool = false,
        acceptedCertificate: ServerCertificate? = nil,
        customHeaderNames: [String] = [],
        defaultEnvironmentId: String? = nil,
        isDemo: Bool = false,
        tugtainer: TugtainerLink? = nil
    ) {
        self.id = id
        self.name = name
        self.backendType = backendType
        self.baseURL = baseURL
        self.authMethod = authMethod ?? backendType.defaultAuthMethod
        self.allowInsecureTLS = allowInsecureTLS
        self.acceptedCertificate = acceptedCertificate
        self.customHeaderNames = customHeaderNames
        self.defaultEnvironmentId = defaultEnvironmentId
        self.isDemo = isDemo
        self.tugtainer = tugtainer
    }

    mutating func dropUnusableCertificates() {
        acceptedCertificate = acceptedCertificate?.retained(for: baseURL, allowed: allowInsecureTLS)
        tugtainer?.dropUnusableCertificate()
    }
}

private extension ServerCertificate {
    func retained(for address: String, allowed: Bool) -> ServerCertificate? {
        guard allowed, let url = ServerAddress(address)?.url,
              url.scheme?.lowercased() == "https", let host = url.host,
              matches(tlsHost: host, port: url.port ?? 443) else { return nil }
        return self
    }
}
