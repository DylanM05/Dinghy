import Foundation

/// A response that cannot be used as Portainer inventory.
public enum PortainerInventoryHTTPError: Error, Equatable, Sendable {
    case nonHTTPResponse
    case authenticationFailed(statusCode: Int)
    case redirect(statusCode: Int)
    case serverError(statusCode: Int)
}

public enum PortainerContainerPathError: Error, Equatable, Sendable {
    case invalidContainerID
    case invalidResource
}

public enum PortainerInventoryConfigurationError: Error, Equatable, Sendable {
    case insecureAddress
    case invalidAPIKey
}

/// Reads Portainer inventory using the isolated HTTPS transport or a caller-provided transport.
public struct PortainerInventoryClient: Sendable {
    private let address: ServerAddress
    private let get: @Sendable (URL) async throws -> Data

    /// Creates an authenticated client using the isolated HTTPS inventory transport.
    public init(address: ServerAddress, credentials: ServerCredentials) throws {
        try self.init(address: address, credentials: credentials, configuration: nil)
    }

    init(address: ServerAddress, credentials: ServerCredentials, configuration: URLSessionConfiguration?) throws {
        let transport = PortainerInventoryTransport(address: address, configuration: configuration)
        try self.init(http: transport.data(for:), address: address, credentials: credentials)
    }

    public init(address: ServerAddress, get: @escaping @Sendable (URL) async throws -> Data) {
        self.address = address
        self.get = get
    }

    /// Validates HTTP responses before passing successful bodies to the inventory decoders.
    public init(
        http: @escaping @Sendable (URLRequest) async throws -> (Data, URLResponse),
        address: ServerAddress
    ) {
        self.init(address: address, get: { url in
            var request = URLRequest(url: url)
            request.httpMethod = "GET"
            let (data, response) = try await http(request)
            try Task.checkCancellation()
            guard let response = response as? HTTPURLResponse else {
                throw PortainerInventoryHTTPError.nonHTTPResponse
            }
            switch response.statusCode {
            case 200...299: return data
            case 401, 403: throw PortainerInventoryHTTPError.authenticationFailed(statusCode: response.statusCode)
            case 300...399: throw PortainerInventoryHTTPError.redirect(statusCode: response.statusCode)
            default: throw PortainerInventoryHTTPError.serverError(statusCode: response.statusCode)
            }
        })
    }

    /// The transport must enforce TLS and prevent automatic redirects.
    public init(
        http: @escaping @Sendable (URLRequest) async throws -> (Data, URLResponse),
        address: ServerAddress,
        credentials: ServerCredentials
    ) throws {
        self.init(http: try authenticatedPortainerHTTP(address: address, credentials: credentials, http: http),
                  address: address)
    }

    public func discoverEnvironments() async throws -> PortainerEnvironmentDiscovery {
        let url = address.url.appendingPathComponent("api/endpoints")
        return try PortainerEnvironmentDiscovery.decode(from: await fetch(url))
    }

    public func containers(in environment: PortainerEnvironment) async throws -> [ContainerSummary] {
        let url = address.url
            .appendingPathComponent("api/endpoints")
            .appendingPathComponent(environment.id)
            .appendingPathComponent("docker/containers/json")
            .appending(queryItems: [URLQueryItem(name: "all", value: "1")])
        return try ContainerInventory.decode(from: await fetch(url))
    }

    /// Loads managed stack summaries for one environment without fetching stack details.
    public func stacks(in environment: PortainerEnvironment) async throws -> [PortainerStackSummary] {
        guard !environment.id.isEmpty,
              environment.id.utf8.allSatisfy({ (48...57).contains($0) }),
              let endpointID = Int(environment.id), endpointID > 0 else {
            throw PortainerStackInventoryError.invalidEnvironmentID
        }
        let url = address.url.appendingPathComponent("api/stacks")
            .appending(queryItems: [URLQueryItem(name: "filters", value: "{\"EndpointID\":\(endpointID)}")])
        return try PortainerStackSummary.decode(from: await fetch(url), endpointID: endpointID)
    }

    func containerData(in environment: PortainerEnvironment, containerID: String, resource: String, query: [URLQueryItem]) async throws -> Data {
        guard !containerID.isEmpty, containerID.utf8.count <= 64,
              containerID.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else {
            throw PortainerContainerPathError.invalidContainerID
        }
        guard resource == "stats" || resource == "logs" || resource == "json" else {
            throw PortainerContainerPathError.invalidResource
        }
        let url = address.url.appendingPathComponent("api/endpoints")
            .appendingPathComponent(environment.id)
            .appendingPathComponent("docker/containers")
            .appendingPathComponent(containerID)
            .appendingPathComponent(resource)
        return try await fetch(query.isEmpty ? url : url.appending(queryItems: query))
    }

    private func fetch(_ url: URL) async throws -> Data {
        try Task.checkCancellation()
        let data = try await get(url)
        try Task.checkCancellation()
        return data
    }
}

func authenticatedPortainerHTTP(
    address: ServerAddress,
    credentials: ServerCredentials,
    http: @escaping @Sendable (URLRequest) async throws -> (Data, URLResponse)
) throws -> @Sendable (URLRequest) async throws -> (Data, URLResponse) {
    guard address.url.scheme?.lowercased() == "https" else {
        throw PortainerInventoryConfigurationError.insecureAddress
    }
    guard let apiKey = credentials.apiKey, !apiKey.isEmpty,
          apiKey.utf8.allSatisfy({ (0x21...0x7e).contains($0) }) else {
        throw PortainerInventoryConfigurationError.invalidAPIKey
    }
    return { request in
        var authenticatedRequest = request
        authenticatedRequest.setValue(apiKey, forHTTPHeaderField: "X-API-Key")
        return try await http(authenticatedRequest)
    }
}
