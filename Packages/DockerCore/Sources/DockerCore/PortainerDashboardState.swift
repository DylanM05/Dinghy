import Foundation
import Observation

public struct DashboardInventory: Sendable {
    public let containers: [ContainerSummary]
    public let projects: [ComposeProject]
    public let standalone: [ContainerSummary]

    public init(containers: [ContainerSummary]) {
        self.containers = containers
        (projects, standalone) = ComposeInventory.group(containers: containers)
    }

    // Only use for containers returned by ContainerInventory.decode, which sorts by name.
    init(nameSortedContainers containers: [ContainerSummary]) {
        self.containers = containers
        (projects, standalone) = ComposeInventory.group(containers: containers, namesAlreadySorted: true)
    }
}

/// Session-only dashboard selection and inventory. All mutations are isolated to the UI actor.
@Observable @MainActor
public final class PortainerDashboardState {
    public private(set) var discovery: PortainerEnvironmentDiscovery?
    public private(set) var selectedEnvironment: PortainerEnvironment?
    public private(set) var inventory: DashboardInventory?
    public var containers: [ContainerSummary]? { inventory?.containers }
    public private(set) var lastSuccess: Date?
    public private(set) var errorMessage: String?
    public private(set) var loading = false
    private let client: PortainerInventoryClient
    private var generation = 0

    public init(client: PortainerInventoryClient) {
        self.client = client
    }

    /// Changes the selection immediately, invalidating any in-flight work and old inventory.
    public func selectEnvironment(id: String) {
        guard let environment = discovery?.environments.first(where: { $0.id == id }),
              environment.id != selectedEnvironment?.id else { return }
        generation += 1
        selectedEnvironment = environment
        inventory = nil
        lastSuccess = nil
        errorMessage = nil
        loading = true
    }

    /// Rediscovery retains the selected ID; selecting an environment can load it directly.
    public func load(discover: Bool = true) async {
        guard !Task.isCancelled else { return }
        generation += 1
        let request = generation
        loading = true
        errorMessage = nil
        defer { if generation == request { loading = false } }
        do {
            if discover || discovery == nil {
                let found = try await client.discoverEnvironments()
                try Task.checkCancellation()
                guard generation == request else { return }
                discovery = found
                let environment = found.environment(preferredID: selectedEnvironment?.id)
                if environment?.id != selectedEnvironment?.id {
                    inventory = nil
                    lastSuccess = nil
                }
                selectedEnvironment = environment
            }
            guard let environment = selectedEnvironment else { return }
            let loaded = try await loadInventory(in: environment)
            try Task.checkCancellation()
            guard generation == request else { return }
            inventory = loaded
            lastSuccess = Date()
        } catch {
            guard generation == request, !Task.isCancelled, !(error is CancellationError) else { return }
            errorMessage = PortainerDashboardErrorMessage.message(for: error)
        }
    }

    private nonisolated func loadInventory(in environment: PortainerEnvironment) async throws -> DashboardInventory {
        let containers = try await client.containers(in: environment)
        try Task.checkCancellation()
        return DashboardInventory(nameSortedContainers: containers)
    }
}
