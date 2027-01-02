import Foundation

public struct PortainerEnvironment: Equatable, Sendable {
    public let id: String
    public let name: String
    public let status: String
    public let isOnline: Bool
}

public struct PortainerEnvironmentDiscovery: Equatable, Sendable {
    public let environments: [PortainerEnvironment]
    public let skippedUnsupportedCount: Int
    public let skippedNote: String?

    public static func decode(from data: Data) throws -> Self {
        let endpoints = try JSONDecoder().decode([Endpoint].self, from: data)
        var environments: [PortainerEnvironment] = []
        var skippedEdge = 0
        for endpoint in endpoints {
            switch endpoint.type {
            case 1, 2:
                let online = endpoint.status == 1
                environments.append(PortainerEnvironment(
                    id: String(endpoint.id), name: endpoint.name,
                    status: online ? "online" : "offline", isOnline: online
                ))
            case 4, 7:
                skippedEdge += 1
            default:
                break
            }
        }
        let note = skippedEdge > 0
            ? "\(skippedEdge) Portainer Edge environment\(skippedEdge == 1 ? "" : "s") skipped (live Docker proxy & streaming logs require Standard or Agent endpoints)."
            : nil
        return Self(environments: environments, skippedUnsupportedCount: skippedEdge, skippedNote: note)
    }
}

private struct Endpoint: Decodable {
    let id: Int
    let name: String
    let type: Int
    let status: Int

    enum CodingKeys: String, CodingKey {
        case id = "Id", name = "Name", type = "Type", status = "Status"
    }
}

public extension PortainerInventoryClient {
    /// Checks access to environment discovery and summarizes supported and skipped endpoints.
    func testConnection() async throws -> String {
        let discovery = try await discoverEnvironments()
        let count = discovery.environments.count
        let environments = "\(count) environment\(count == 1 ? "" : "s")"
        if discovery.skippedUnsupportedCount > 0 {
            return "Connected to Portainer (\(environments), \(discovery.skippedUnsupportedCount) Edge skipped)"
        }
        return "Connected to Portainer (\(environments))"
    }
}
