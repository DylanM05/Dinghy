@testable import DockerCore
import Foundation
import os
import Testing

private final class DashboardProtocol: URLProtocol, @unchecked Sendable {
    static let requests = OSAllocatedUnfairLock(initialState: [URLRequest]())

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.requests.withLock { $0.append(request) }
        let body: String
        switch request.url?.path {
        case "/proxy/api/endpoints":
            body = #"[{"Id":2,"Name":"Agent","Type":2,"Status":1}]"#
        case "/proxy/api/endpoints/2/docker/containers/json":
            body = #"[{"Id":"abc","Names":["/web"]}]"#
        default:
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@Test func productionDashboardUsesAuthenticatedIsolatedTransport() async throws {
    DashboardProtocol.requests.withLock { $0.removeAll() }
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [DashboardProtocol.self]
    let client = try PortainerInventoryClient(address: ServerAddress("https://example.com/proxy")!,
                                               credentials: ServerCredentials(apiKey: "synthetic-key"),
                                               configuration: configuration)
    let result = try await client.refreshDashboard()
    #expect(result.selectedEnvironment?.id == "2")
    #expect(result.containers.map(\.name) == ["web"])
    let requests = DashboardProtocol.requests.withLock { $0 }
    #expect(requests.count == 2)
    #expect(requests.map { $0.url?.path } == ["/proxy/api/endpoints", "/proxy/api/endpoints/2/docker/containers/json"])
    #expect(requests.map { $0.url?.query } == [nil, "all=1"])
    for request in requests {
        #expect(request.httpMethod == "GET")
        #expect(request.value(forHTTPHeaderField: "X-API-Key") == "synthetic-key")
    }
}

@Test func productionDashboardRejectsInvalidConfiguration() {
    #expect(throws: PortainerInventoryConfigurationError.insecureAddress) {
        try PortainerInventoryClient(address: ServerAddress("http://example.com")!, credentials: ServerCredentials(apiKey: "synthetic-key"))
    }
    for key in [nil, "", "invalid key", "invalid\nkey", "é"] as [String?] {
        #expect(throws: PortainerInventoryConfigurationError.invalidAPIKey) {
            try PortainerInventoryClient(address: ServerAddress("https://example.com")!, credentials: ServerCredentials(apiKey: key))
        }
    }
}
