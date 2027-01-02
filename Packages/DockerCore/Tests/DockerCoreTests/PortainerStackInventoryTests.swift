import DockerCore
import Foundation
import Testing

private func stackEnvironment(_ id: Int = 42) throws -> PortainerEnvironment {
    let data = Data("[{\"Id\":\(id),\"Name\":\"Local\",\"Type\":1,\"Status\":1}]".utf8)
    return try #require(PortainerEnvironmentDiscovery.decode(from: data).environments.first)
}

@Test func managedStacksUseFilteredProxyRouteAndKeepOnlySafeFields() async throws {
    let client = try PortainerInventoryClient(http: { request in
        #expect(request.httpMethod == "GET")
        #expect(request.value(forHTTPHeaderField: "X-API-Key") == "fixture-key")
        let url = try #require(request.url)
        #expect(url.path == "/proxy/api/stacks")
        #expect(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems == [URLQueryItem(name: "filters", value: #"{"EndpointID":42}"#)])
        let body = #"[{"Id":7,"EndpointId":42,"Name":"web","Status":1,"GitConfig":{"URL":"secret-git-url","Authentication":{"Password":"secret-password"}},"Env":[{"name":"TOKEN","value":"secret-env"}],"ProjectPath":"secret-path"},{"Id":8,"EndpointId":42,"Name":"worker","Status":2,"GitConfig":null}]"#
        return (Data(body.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }, address: ServerAddress("https://example.com/proxy/")!, credentials: ServerCredentials(apiKey: "fixture-key"))
    let stacks = try await client.stacks(in: stackEnvironment())
    #expect(stacks.map(\.id) == [7, 8])
    #expect(stacks.map(\.name) == ["web", "worker"])
    #expect(stacks.map(\.status) == [.running, .stopped])
    #expect(stacks.map(\.isGitBacked) == [true, false])
    let description = String(reflecting: stacks)
    for secret in ["secret-git-url", "secret-password", "secret-env", "secret-path"] {
        #expect(!description.contains(secret))
    }
}

@Test func managedStacksRejectInvalidResponses() async throws {
    let environment = try stackEnvironment()
    for body in [
        #"[{"Id":1,"EndpointId":42,"Name":"web","Status":1,"GitConfig":false}]"#,
        #"[{"Id":1,"EndpointId":43,"Name":"web","Status":1}]"#,
        #"[{"Id":1,"Name":"web","Status":1}]"#,
        #"[{"Id":0,"EndpointId":42,"Name":"web","Status":1}]"#,
        #"[{"Id":1,"EndpointId":42,"Name":"  ","Status":1}]"#,
        #"[{"Id":1,"EndpointId":42,"Name":"a","Status":1},{"Id":1,"EndpointId":42,"Name":"b","Status":1}]"#,
        #"[{"Id":"secret-value","EndpointId":42,"Name":"a","Status":1}]"#,
        ""
    ] {
        let client = PortainerInventoryClient(address: ServerAddress("https://example.com")!) { _ in Data(body.utf8) }
        await #expect(throws: PortainerStackInventoryError.invalidResponse) { try await client.stacks(in: environment) }
    }
    let empty = PortainerInventoryClient(address: ServerAddress("https://example.com")!) { _ in Data("[]".utf8) }
    #expect(try await empty.stacks(in: environment).isEmpty)
    let invalid = try stackEnvironment(0)
    await #expect(throws: PortainerStackInventoryError.invalidEnvironmentID) { try await empty.stacks(in: invalid) }
}

@Test func managedStacksPropagateFailuresAndCancellation() async throws {
    let environment = try stackEnvironment()
    let address = ServerAddress("https://example.com")!
    let offline = PortainerInventoryClient(address: address) { _ in throw URLError(.notConnectedToInternet) }
    await #expect(throws: URLError.self) { try await offline.stacks(in: environment) }
    let failed = PortainerInventoryClient(http: { request in
        (Data("secret-body".utf8), HTTPURLResponse(url: request.url!, statusCode: 500, httpVersion: nil, headerFields: nil)!)
    }, address: address)
    await #expect(throws: PortainerInventoryHTTPError.serverError(statusCode: 500)) { try await failed.stacks(in: environment) }
    let before = PortainerInventoryClient(address: address) { _ in
        Issue.record("Cancelled request reached transport")
        return Data("[]".utf8)
    }
    let first = Task {
        withUnsafeCurrentTask { $0?.cancel() }
        return try await before.stacks(in: environment)
    }
    await #expect(throws: CancellationError.self) { try await first.value }
    let after = PortainerInventoryClient(address: address) { _ in
        withUnsafeCurrentTask { $0?.cancel() }
        return Data("[]".utf8)
    }
    let second = Task { try await after.stacks(in: environment) }
    await #expect(throws: CancellationError.self) { try await second.value }
}
