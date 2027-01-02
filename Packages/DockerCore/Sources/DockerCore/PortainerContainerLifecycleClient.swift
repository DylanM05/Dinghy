import Foundation

public enum ContainerLifecycleAction: String, CaseIterable, Sendable {
    case start, stop, restart, pause, unpause
}

public enum ContainerLifecycleResult: Equatable, Sendable {
    case completed
    case unchanged
}

public enum ContainerLifecycleError: Error, Equatable, Sendable {
    case invalidEnvironment
    case invalidContainerID
    /// The request was dispatched, but its effect could not be determined.
    case unknownOutcome
}

/// Performs one explicitly selected lifecycle action through Portainer's Docker proxy.
public struct PortainerContainerLifecycleClient: Sendable {
    private let address: ServerAddress
    private let apiKey: String
    private let http: @Sendable (URLRequest) async throws -> (Data, URLResponse)

    public init(address: ServerAddress, credentials: ServerCredentials) throws {
        let transport = LifecycleTransport()
        try self.init(address: address, credentials: credentials, http: transport.data(for:))
    }

    /// The injected transport must enforce TLS and reject redirects.
    public init(address: ServerAddress, credentials: ServerCredentials,
                http: @escaping @Sendable (URLRequest) async throws -> (Data, URLResponse)) throws {
        guard address.url.scheme?.lowercased() == "https" else {
            throw PortainerInventoryConfigurationError.insecureAddress
        }
        guard let key = credentials.apiKey, !key.isEmpty,
              key.utf8.allSatisfy({ (0x21...0x7e).contains($0) }) else {
            throw PortainerInventoryConfigurationError.invalidAPIKey
        }
        self.address = address
        self.apiKey = key
        self.http = http
    }

    public func performAction(_ action: ContainerLifecycleAction, in environment: PortainerEnvironment,
                              containerID: String) async throws -> ContainerLifecycleResult {
        guard let id = Int(environment.id), id > 0, String(id) == environment.id else {
            throw ContainerLifecycleError.invalidEnvironment
        }
        guard containerID.utf8.count == 64,
              containerID.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else {
            throw ContainerLifecycleError.invalidContainerID
        }
        try Task.checkCancellation()
        var url = address.url.appendingPathComponent("api/endpoints")
            .appendingPathComponent(environment.id).appendingPathComponent("docker/containers")
            .appendingPathComponent(containerID).appendingPathComponent(action.rawValue)
        if action == .stop || action == .restart {
            url = url.appending(queryItems: [URLQueryItem(name: "t", value: "10")])
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(apiKey, forHTTPHeaderField: "X-API-Key")
        do {
            let (_, response) = try await http(request)
            guard !Task.isCancelled, let response = response as? HTTPURLResponse else {
                throw ContainerLifecycleError.unknownOutcome
            }
            if response.statusCode == 204 { return .completed }
            if response.statusCode == 304 && (action == .start || action == .stop) { return .unchanged }
            throw ContainerLifecycleError.unknownOutcome
        } catch {
            throw ContainerLifecycleError.unknownOutcome
        }
    }
}

private final class LifecycleTransport: Sendable {
    private let session = URLSession(configuration: .isolated(copying: nil),
                                     delegate: InventorySessionDelegate(), delegateQueue: nil)

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        try await session.data(for: request)
    }

    deinit { session.invalidateAndCancel() }
}
