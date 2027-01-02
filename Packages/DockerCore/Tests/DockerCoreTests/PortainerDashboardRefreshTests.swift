import DockerCore
import Foundation
import Testing

private let dashboardEndpoints = Data(#"[{"Id":1,"Name":"Offline","Type":1,"Status":2},{"Id":2,"Name":"Agent","Type":2,"Status":1},{"Id":3,"Name":"Edge","Type":4,"Status":1}]"#.utf8)
private let dashboardAddress = ServerAddress("https://example.com/proxy")!

@Test func dashboardSelectsRequestedEnvironmentAndKeepsDiscovery() async throws {
    let client = PortainerInventoryClient(address: dashboardAddress) { url in
        switch url.path {
        case "/proxy/api/endpoints": return dashboardEndpoints
        case "/proxy/api/endpoints/2/docker/containers/json":
            #expect(url.query == "all=1")
            return Data(#"[{"Id":"abc","Names":["/web"]}]"#.utf8)
        default: throw URLError(.badURL)
        }
    }
    let result = try await client.refreshDashboard(requestedEnvironmentID: "2")
    #expect(result.selectedEnvironment?.id == "2")
    #expect(result.containers.map(\.name) == ["web"])
    #expect(result.discovery.skippedUnsupportedCount == 1)
    #expect(result.discovery.skippedNote != nil)
}

@Test func dashboardFallsBackToFirstEvenWhenOffline() async throws {
    let client = PortainerInventoryClient(address: dashboardAddress) { url in
        if url.path == "/proxy/api/endpoints" { return dashboardEndpoints }
        #expect(url.path == "/proxy/api/endpoints/1/docker/containers/json")
        return Data("[]".utf8)
    }
    for requested in [nil, "missing"] as [String?] {
        let result = try await client.refreshDashboard(requestedEnvironmentID: requested)
        #expect(result.selectedEnvironment?.id == "1")
        #expect(result.selectedEnvironment?.isOnline == false)
        #expect(result.containers.isEmpty)
    }
}

@Test func dashboardDoesNotFetchContainersWithoutSupportedEnvironment() async throws {
    for fixture in ["[]", #"[{"Id":3,"Name":"Edge","Type":4,"Status":1}]"#] {
        let client = PortainerInventoryClient(address: dashboardAddress) { url in
            #expect(url.path == "/proxy/api/endpoints")
            guard url.path == "/proxy/api/endpoints" else { throw URLError(.badURL) }
            return Data(fixture.utf8)
        }
        let result = try await client.refreshDashboard(requestedEnvironmentID: "3")
        #expect(result.selectedEnvironment == nil)
        #expect(result.containers.isEmpty)
        #expect(result.discovery.skippedUnsupportedCount == (fixture == "[]" ? 0 : 1))
    }
}

@Test func dashboardPropagatesErrorsFromBothRequests() async throws {
    let discoveryFailure = PortainerInventoryClient(address: dashboardAddress) { _ in throw URLError(.notConnectedToInternet) }
    await #expect(throws: URLError(.notConnectedToInternet)) { try await discoveryFailure.refreshDashboard() }
    let inventoryFailure = PortainerInventoryClient(address: dashboardAddress) { url in
        if url.path == "/proxy/api/endpoints" { return dashboardEndpoints }
        throw URLError(.timedOut)
    }
    await #expect(throws: URLError(.timedOut)) { try await inventoryFailure.refreshDashboard() }
    let badInventory = PortainerInventoryClient(address: dashboardAddress) { url in
        url.path == "/proxy/api/endpoints" ? dashboardEndpoints : Data("invalid".utf8)
    }
    await #expect(throws: DecodingError.self) { try await badInventory.refreshDashboard() }
}

@Test func dashboardPropagatesCancellationDuringEitherRequest() async throws {
    for cancelDiscovery in [true, false] {
        let client = PortainerInventoryClient(address: dashboardAddress) { url in
            if cancelDiscovery || url.path != "/proxy/api/endpoints" {
                withUnsafeCurrentTask { $0?.cancel() }
            }
            return url.path == "/proxy/api/endpoints" ? dashboardEndpoints : Data("[]".utf8)
        }
        let task = Task { try await client.refreshDashboard() }
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}

@Test func dashboardErrorsNeverExposeUnderlyingDetails() {
    let secret = "sensitive-api-key"
    let errors: [any Error] = [
        URLError(.badServerResponse, userInfo: [NSLocalizedDescriptionKey: secret]),
        PortainerInventoryHTTPError.authenticationFailed(statusCode: 401),
        PortainerInventoryConfigurationError.invalidAPIKey
    ]
    for error in errors {
        #expect(!PortainerDashboardErrorMessage.message(for: error).contains(secret))
    }
    #expect(PortainerDashboardErrorMessage.message(for: errors[1]).contains("Authentication failed"))
}
