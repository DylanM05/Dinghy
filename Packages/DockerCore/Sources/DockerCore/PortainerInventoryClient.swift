import Foundation

/// Reads Portainer inventory using a caller-provided, authenticated GET transport.
public struct PortainerInventoryClient: Sendable {
    private let address: ServerAddress
    private let get: @Sendable (URL) async throws -> Data

    public init(address: ServerAddress, get: @escaping @Sendable (URL) async throws -> Data) {
        self.address = address
        self.get = get
    }

    public func discoverEnvironments() async throws -> PortainerEnvironmentDiscovery {
        let url = address.url.appendingPathComponent("api/endpoints")
        return try PortainerEnvironmentDiscovery.decode(from: await fetch(url))
    }

    public func containers(in environment: PortainerEnvironment) async throws -> [ContainerSummary] {
        let path = address.url
            .appendingPathComponent("api/endpoints")
            .appendingPathComponent(environment.id)
            .appendingPathComponent("docker/containers/json")
        var components = URLComponents(url: path, resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "all", value: "1")]
        return try ContainerInventory.decode(from: await fetch(components.url!))
    }

    private func fetch(_ url: URL) async throws -> Data {
        try Task.checkCancellation()
        let data = try await get(url)
        try Task.checkCancellation()
        return data
    }
}
