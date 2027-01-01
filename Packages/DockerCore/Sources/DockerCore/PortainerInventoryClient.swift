import Foundation

/// A response that cannot be used as Portainer inventory.
public enum PortainerInventoryHTTPError: Error, Equatable, Sendable {
    case nonHTTPResponse
    case authenticationFailed(statusCode: Int)
    case redirect(statusCode: Int)
    case serverError(statusCode: Int)
}

/// Reads Portainer inventory using a caller-provided, authenticated GET transport.
public struct PortainerInventoryClient: Sendable {
    private let address: ServerAddress
    private let get: @Sendable (URL) async throws -> Data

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

    private func fetch(_ url: URL) async throws -> Data {
        try Task.checkCancellation()
        let data = try await get(url)
        try Task.checkCancellation()
        return data
    }
}
