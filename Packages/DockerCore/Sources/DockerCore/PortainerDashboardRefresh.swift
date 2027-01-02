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
        guard let selected = discovery.environment(preferredID: requestedEnvironmentID) else {
            return PortainerDashboardRefresh(discovery: discovery, selectedEnvironment: nil, containers: [])
        }
        let inventory = try await containers(in: selected)
        return PortainerDashboardRefresh(discovery: discovery, selectedEnvironment: selected, containers: inventory)
    }
}

extension PortainerEnvironmentDiscovery {
    func environment(preferredID: String?) -> PortainerEnvironment? {
        preferredID.flatMap { id in environments.first { $0.id == id } } ?? environments.first
    }
}
