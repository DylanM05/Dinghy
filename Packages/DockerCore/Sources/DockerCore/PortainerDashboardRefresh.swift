/// The discovery and inventory returned by a read-only dashboard refresh.
public struct PortainerDashboardRefresh: Equatable, Sendable {
    public let discovery: PortainerEnvironmentDiscovery
    public let selectedEnvironment: PortainerEnvironment?
    public let containers: [ContainerSummary]
}

extension PortainerInventoryClient {
    /// Discovers environments and loads containers for the requested or first supported one.
    public func refreshDashboard(requestedEnvironmentID: String? = nil) async throws -> PortainerDashboardRefresh {
        let discovery = try await discoverEnvironments()
        let requested = requestedEnvironmentID.flatMap { id in
            discovery.environments.first { $0.id == id }
        }
        guard let selected = requested ?? discovery.environments.first else {
            return PortainerDashboardRefresh(discovery: discovery, selectedEnvironment: nil, containers: [])
        }
        let inventory = try await containers(in: selected)
        return PortainerDashboardRefresh(discovery: discovery, selectedEnvironment: selected, containers: inventory)
    }
}
