import DockerCore
import Foundation
import Testing

@Test func portainerClientUsesProxyRoutesAndDecoders() async throws {
    let client = PortainerInventoryClient(address: ServerAddress("https://example.com/proxy/")!) { url in
        switch url.absoluteString {
        case "https://example.com/proxy/api/endpoints":
            return Data(#"[{"Id":42,"Name":"Local","Type":1,"Status":2}]"#.utf8)
        case "https://example.com/proxy/api/endpoints/42/docker/containers/json?all=1":
            return Data(#"[{"Id":"abc","Names":["/web"],"State":"running"}]"#.utf8)
        default:
            throw URLError(.badURL)
        }
    }
    let discovery = try await client.discoverEnvironments()
    let environment = try #require(discovery.environments.first)
    #expect(!environment.isOnline)
    let containers = try await client.containers(in: environment)
    #expect(containers.map(\.name) == ["web"])
    #expect(containers.first?.state == .running)
}

@Test func portainerClientHandlesEmptyResults() async throws {
    let client = PortainerInventoryClient(address: ServerAddress("https://example.com")!) { _ in Data("[]".utf8) }
    let result = try await client.discoverEnvironments()
    #expect(result.environments.isEmpty)
    let fixture = Data(#"[{"Id":1,"Name":"Local","Type":1,"Status":1}]"#.utf8)
    let environment = try #require(PortainerEnvironmentDiscovery.decode(from: fixture).environments.first)
    #expect(try await client.containers(in: environment).isEmpty)
}

@Test func portainerClientPropagatesOfflineError() async throws {
    let client = PortainerInventoryClient(address: ServerAddress("https://example.com")!) { _ in
        throw URLError(.notConnectedToInternet)
    }
    do {
        _ = try await client.discoverEnvironments()
        Issue.record("Expected offline error")
    } catch let error as URLError {
        #expect(error.code == .notConnectedToInternet)
    }
}

@Test func portainerClientChecksCancellationBeforeAndAfterTransport() async throws {
    let before = PortainerInventoryClient(address: ServerAddress("https://example.com")!) { _ in
        Issue.record("Transport should not run after cancellation")
        return Data("[]".utf8)
    }
    let first = Task {
        withUnsafeCurrentTask { $0?.cancel() }
        return try await before.discoverEnvironments()
    }
    await #expect(throws: CancellationError.self) { try await first.value }

    let after = PortainerInventoryClient(address: ServerAddress("https://example.com")!) { _ in
        withUnsafeCurrentTask { $0?.cancel() }
        return Data("[]".utf8)
    }
    let second = Task { try await after.discoverEnvironments() }
    await #expect(throws: CancellationError.self) { try await second.value }
}
