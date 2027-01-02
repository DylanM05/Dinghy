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

@Test func portainerHTTPClientValidatesResponses() async throws {
    let address = ServerAddress("https://example.com/proxy/")!
    let body = Data(#"[{"Id":1,"Name":"Local","Type":1,"Status":1}]"#.utf8)
    for status in [200, 299, 300, 301, 302, 399, 401, 403, 404, 500] {
        let client = PortainerInventoryClient(http: { request in
            #expect(request.httpMethod == "GET")
            #expect(request.url?.absoluteString == "https://example.com/proxy/api/endpoints")
            return (body, HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil,
                                          headerFields: ["Location": "https://secret.example/path"])!)
        }, address: address)
        switch status {
        case 200...299:
            #expect(try await client.discoverEnvironments().environments.count == 1)
        case 300...399:
            await #expect(throws: PortainerInventoryHTTPError.redirect(statusCode: status)) {
                try await client.discoverEnvironments()
            }
        case 401, 403:
            await #expect(throws: PortainerInventoryHTTPError.authenticationFailed(statusCode: status)) {
                try await client.discoverEnvironments()
            }
        default:
            await #expect(throws: PortainerInventoryHTTPError.serverError(statusCode: status)) {
                try await client.discoverEnvironments()
            }
        }
    }
}

@Test func portainerNoContentIsNotAnEmptyInventory() async throws {
    let address = try #require(ServerAddress("https://example.com"))
    let client = PortainerInventoryClient(http: { request in
        let url = try #require(request.url)
        let response = try #require(HTTPURLResponse(url: url, statusCode: 204, httpVersion: nil, headerFields: nil))
        return (Data(), response)
    }, address: address)
    await #expect(throws: DecodingError.self) { try await client.discoverEnvironments() }
}

@Test func portainerHTTPClientPropagatesTransportAndCancellation() async throws {
    let address = ServerAddress("https://example.com")!
    let nonHTTP = PortainerInventoryClient(http: { request in
        (Data("[]".utf8), URLResponse(url: request.url!, mimeType: nil, expectedContentLength: 0, textEncodingName: nil))
    }, address: address)
    await #expect(throws: PortainerInventoryHTTPError.nonHTTPResponse) { try await nonHTTP.discoverEnvironments() }

    let offline = PortainerInventoryClient(http: { _ in throw URLError(.notConnectedToInternet) }, address: address)
    do {
        _ = try await offline.discoverEnvironments()
        Issue.record("Expected offline error")
    } catch let error as URLError {
        #expect(error.code == .notConnectedToInternet)
    }

    let cancelled = PortainerInventoryClient(http: { request in
        withUnsafeCurrentTask { $0?.cancel() }
        return (Data("[]".utf8), HTTPURLResponse(url: request.url!, statusCode: 500, httpVersion: nil, headerFields: nil)!)
    }, address: address)
    let task = Task { try await cancelled.discoverEnvironments() }
    await #expect(throws: CancellationError.self) { try await task.value }
}

@Test func portainerAPIKeyAuthenticatesBothRoutes() async throws {
    let address = try #require(ServerAddress("https://example.com/proxy"))
    let credentials = ServerCredentials(apiKey: "ptr_synthetic-key", password: "unused", customHeaders: ["Authorization": "unused"])
    let client = try PortainerInventoryClient(http: { request in
        #expect(request.httpMethod == "GET")
        #expect(request.value(forHTTPHeaderField: "X-API-Key") == "ptr_synthetic-key")
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
        let url = try #require(request.url)
        let body: String
        switch url.absoluteString {
        case "https://example.com/proxy/api/endpoints":
            body = #"[{"Id":42,"Name":"Local","Type":1,"Status":1}]"#
        case "https://example.com/proxy/api/endpoints/42/docker/containers/json?all=1":
            body = #"[{"Id":"abc","Names":["/web"],"State":"running"}]"#
        default: throw URLError(.badURL)
        }
        return (Data(body.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }, address: address, credentials: credentials)
    let environment = try #require(try await client.discoverEnvironments().environments.first)
    #expect(try await client.containers(in: environment).map(\.name) == ["web"])
}

@Test func portainerAPIKeyRejectsInvalidConfiguration() throws {
    let https = try #require(ServerAddress("https://example.com"))
    let http = try #require(ServerAddress("http://example.com"))
    let transport: @Sendable (URLRequest) async throws -> (Data, URLResponse) = { _ in
        Issue.record("Transport must not run")
        throw URLError(.badURL)
    }
    #expect(throws: PortainerInventoryConfigurationError.insecureAddress) {
        try PortainerInventoryClient(http: transport, address: http, credentials: ServerCredentials(apiKey: "fixture"))
    }
    for key: String? in [nil, "", " ", " key", "key\nvalue", "key\rvalue", "key\tvalue", "kéy", "key\u{7f}"] {
        #expect(throws: PortainerInventoryConfigurationError.invalidAPIKey) {
            try PortainerInventoryClient(http: transport, address: https, credentials: ServerCredentials(apiKey: key))
        }
    }
}

@Test func portainerAPIKeyUsesHTTPStatusValidation() async throws {
    let address = try #require(ServerAddress("https://example.com"))
    for status in [302, 401, 403, 500] {
        let client = try PortainerInventoryClient(http: { request in
            #expect(request.value(forHTTPHeaderField: "X-API-Key") == "synthetic-key")
            return (Data(), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }, address: address, credentials: ServerCredentials(apiKey: "synthetic-key"))
        let expected: PortainerInventoryHTTPError = switch status {
        case 302: .redirect(statusCode: status)
        case 401, 403: .authenticationFailed(statusCode: status)
        default: .serverError(statusCode: status)
        }
        await #expect(throws: expected) { try await client.discoverEnvironments() }
    }
}
