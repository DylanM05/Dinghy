@testable import DockerCore
import Foundation
import os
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
    var withStream = URLRequest(url: address.url)
    withStream.httpBodyStream = InputStream(data: Data([1]))
    await #expect(throws: PortainerInventoryTransportError.invalidRequest) { try await transport.data(for: withStream) }
    transport.invalidate()
    await #expect(throws: CancellationError.self) { try await client.discoverEnvironments() }
}

private final class BlockingInventoryProtocol: URLProtocol, @unchecked Sendable {
    private static let state = OSAllocatedUnfairLock<AsyncStream<Void>.Continuation?>(initialState: nil)
    private let stopped = OSAllocatedUnfairLock(initialState: false)

    static func reset() -> AsyncStream<Void> {
        AsyncStream { continuation in
            state.withLock { $0 = continuation }
        }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.state.withLock { continuation in
            continuation?.yield()
            continuation?.finish()
            continuation = nil
        }
    }
    override func stopLoading() {
        let shouldFail = stopped.withLock { flag in
            defer { flag = true }
            return !flag
        }
        if shouldFail {
            client?.urlProtocol(self, didFailWithError: URLError(.cancelled))
        }
    }
}

@Test func inventoryTransportInvalidationNormalizesInFlightError() async throws {
    let started = BlockingInventoryProtocol.reset()
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [BlockingInventoryProtocol.self]
    let address = ServerAddress("https://example.com")!
    let transport = PortainerInventoryTransport(address: address, configuration: config)
    let task = Task {
        try await transport.data(for: URLRequest(url: address.url))
    }
    for await _ in started { break }
    transport.invalidate()
    await #expect(throws: CancellationError.self) {
        try await task.value
    }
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

private final class LogsChunkProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let oversized = request.url!.query?.contains("oversized=1") == true || request.url!.query?.contains("follow=0") == true
        let failed = request.url!.query?.contains("failed=1") == true
        let response = HTTPURLResponse(url: request.url!, statusCode: failed ? 401 : 200,
                                       httpVersion: "HTTP/1.1", headerFields: ["Transfer-Encoding": "chunked"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        if failed {
            client?.urlProtocol(self, didLoad: Data([65]))
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        let chunk = Data(repeating: 65, count: 16_384)
        for _ in 0..<(containerLogsByteLimit / chunk.count) {
            client?.urlProtocol(self, didLoad: chunk)
        }
        if oversized {
            client?.urlProtocol(self, didLoad: Data([65]))
            // Leave the response open: the transport must reject before EOF.
        } else {
            client?.urlProtocolDidFinishLoading(self)
        }
    }
    override func stopLoading() {}
}

@Test func inventoryTransportBoundsChunkedLogsBeforeEOF() async throws {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [LogsChunkProtocol.self]
    let address = ServerAddress("https://example.com/proxy")!
    let transport = PortainerInventoryTransport(address: address, configuration: config)
    let path = "https://example.com/proxy/api/endpoints/42/docker/containers/abc/logs"
    let (data, _) = try await transport.data(for: URLRequest(url: URL(string: path)!))
    #expect(data.count == containerLogsByteLimit)
    await #expect(throws: ContainerLogsError.responseTooLarge) {
        try await transport.data(for: URLRequest(url: URL(string: path + "?oversized=1")!))
    }
    let (failedBody, response) = try await transport.data(for: URLRequest(url: URL(string: path + "?failed=1")!))
    #expect(failedBody.isEmpty)
    #expect((response as? HTTPURLResponse)?.statusCode == 401)
}

@Test func productionClientReportsOversizedLogs() async throws {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [LogsChunkProtocol.self]
    let address = ServerAddress("https://example.com")!
    let credentials = ServerCredentials(apiKey: "key")
    let client = try PortainerInventoryClient(address: address, credentials: credentials, configuration: config)
    let environment = try #require(PortainerEnvironmentDiscovery.decode(from: Data(#"[{"Id":42,"Name":"Local","Type":1,"Status":1}]"#.utf8)).environments.first)
    await #expect(throws: ContainerLogsError.responseTooLarge) {
        try await client.fetchRecentLogs(in: environment, containerID: "abc")
    }
}
