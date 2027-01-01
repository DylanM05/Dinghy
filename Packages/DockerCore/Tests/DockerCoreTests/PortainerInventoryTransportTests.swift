@testable import DockerCore
import Foundation
import Testing

private final class InventoryStubProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("[]".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@Test func inventoryTransportAcceptsOnlyHTTPSOriginGET() async throws {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [InventoryStubProtocol.self]
    let address = ServerAddress("https://example.com/proxy")!
    let transport = PortainerInventoryTransport(address: address, configuration: config)
    let client = PortainerInventoryClient(http: transport.data(for:), address: address)
    #expect(try await client.discoverEnvironments().environments.isEmpty)
    for url in ["http://example.com/", "https://other.example/", "https://example.com:444/"] {
        await #expect(throws: PortainerInventoryTransportError.invalidRequest) {
            try await transport.data(for: URLRequest(url: URL(string: url)!))
        }
    }
    var post = URLRequest(url: address.url)
    post.httpMethod = "POST"
    await #expect(throws: PortainerInventoryTransportError.invalidRequest) { try await transport.data(for: post) }
    let insecure = PortainerInventoryTransport(address: ServerAddress("http://example.com")!, configuration: config)
    await #expect(throws: PortainerInventoryTransportError.invalidRequest) {
        try await insecure.data(for: URLRequest(url: URL(string: "http://example.com")!))
    }
    var withBody = URLRequest(url: address.url)
    withBody.httpBody = Data([1])
    await #expect(throws: PortainerInventoryTransportError.invalidRequest) { try await transport.data(for: withBody) }
    transport.invalidate()
    await #expect(throws: CancellationError.self) { try await client.discoverEnvironments() }
}

@Test func inventoryTransportRefusesEveryRedirect() {
    let delegate = InventorySessionDelegate()
    let session = URLSession(configuration: .ephemeral)
    defer { session.invalidateAndCancel() }
    let original = URL(string: "https://example.com/")!
    let task = session.dataTask(with: original)
    let response = HTTPURLResponse(url: original, statusCode: 302, httpVersion: nil, headerFields: nil)!
    for destination in ["https://example.com/next", "https://other.example/", "http://example.com/"] {
        delegate.urlSession(session, task: task, willPerformHTTPRedirection: response,
                            newRequest: URLRequest(url: URL(string: destination)!)) { request in
            #expect(request == nil)
        }
    }
}
