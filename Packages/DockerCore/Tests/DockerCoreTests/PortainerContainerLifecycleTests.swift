@testable import DockerCore
import Foundation
import Testing

private let lifecycleID = String(repeating: "a1", count: 32)
private let lifecycleAddress = ServerAddress("https://example.com/proxy")!
private let lifecycleCredentials = ServerCredentials(apiKey: "test-key")
private let lifecycleEnvironment = PortainerEnvironment(id: "42", name: "test", status: "online", isOnline: true)

@Test func lifecycleBuildsOnlyExpectedRequests() async throws {
    for action in ContainerLifecycleAction.allCases {
        let client = try PortainerContainerLifecycleClient(address: lifecycleAddress, credentials: lifecycleCredentials) { request in
            let query = action == .stop || action == .restart ? "?t=10" : ""
            #expect(request.url?.absoluteString == "https://example.com/proxy/api/endpoints/42/docker/containers/\(lifecycleID)/\(action.rawValue)\(query)")
            #expect(request.httpMethod == "POST")
            #expect(request.value(forHTTPHeaderField: "X-API-Key") == "test-key")
            #expect(request.httpBody == nil && request.httpBodyStream == nil)
            return (Data(), HTTPURLResponse(url: request.url!, statusCode: 204, httpVersion: nil, headerFields: nil)!)
        }
        #expect(!String(reflecting: client).contains("test-key"))
        #expect(try await client.performAction(action, in: lifecycleEnvironment, containerID: lifecycleID) == .completed)
    }
}

@Test func lifecycleRejectsInvalidInputsBeforeDispatch() async throws {
    let never: @Sendable (URLRequest) async throws -> (Data, URLResponse) = { _ in
        Issue.record("Unexpected dispatch")
        throw URLError(.unknown)
    }
    #expect(throws: PortainerInventoryConfigurationError.insecureAddress) {
        try PortainerContainerLifecycleClient(address: ServerAddress("http://example.com")!, credentials: lifecycleCredentials, http: never)
    }
    for key in ["", "bad key", "bad\nkey", "é"] {
        #expect(throws: PortainerInventoryConfigurationError.invalidAPIKey) {
            try PortainerContainerLifecycleClient(address: lifecycleAddress, credentials: ServerCredentials(apiKey: key), http: never)
        }
    }
    let client = try PortainerContainerLifecycleClient(address: lifecycleAddress, credentials: lifecycleCredentials, http: never)
    for id in ["", "abc", String(repeating: "A", count: 64), String(repeating: "a", count: 63) + "/", String(repeating: "a", count: 65)] {
        await #expect(throws: ContainerLifecycleError.invalidContainerID) {
            try await client.performAction(.start, in: lifecycleEnvironment, containerID: id)
        }
    }
    for id in ["0", "-1", "01", "1/2", "999999999999999999999999999999"] {
        let environment = PortainerEnvironment(id: id, name: "", status: "", isOnline: false)
        await #expect(throws: ContainerLifecycleError.invalidEnvironment) {
            try await client.performAction(.start, in: environment, containerID: lifecycleID)
        }
    }
    let cancelled = Task {
        withUnsafeCurrentTask { $0?.cancel() }
        return try await client.performAction(.start, in: lifecycleEnvironment, containerID: lifecycleID)
    }
    await #expect(throws: CancellationError.self) { try await cancelled.value }
}

@Test func lifecycleClassifiesResponsesAndSanitizesFailures() async throws {
    for action in ContainerLifecycleAction.allCases {
        for status in [200, 204, 304, 401, 302, 404, 500] {
            let client = try PortainerContainerLifecycleClient(address: lifecycleAddress, credentials: lifecycleCredentials) { request in
                (Data("secret response".utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
            }
            if status == 204 {
                #expect(try await client.performAction(action, in: lifecycleEnvironment, containerID: lifecycleID) == .completed)
            } else if status == 304 && (action == .start || action == .stop) {
                #expect(try await client.performAction(action, in: lifecycleEnvironment, containerID: lifecycleID) == .unchanged)
            } else {
                await #expect(throws: ContainerLifecycleError.unknownOutcome) {
                    try await client.performAction(action, in: lifecycleEnvironment, containerID: lifecycleID)
                }
            }
        }
    }
    for http in [
        { (_: URLRequest) async throws -> (Data, URLResponse) in throw URLError(.timedOut) },
        { (_: URLRequest) async throws -> (Data, URLResponse) in throw CancellationError() },
        { (request: URLRequest) async throws -> (Data, URLResponse) in (Data(), URLResponse(url: request.url!, mimeType: nil, expectedContentLength: 0, textEncodingName: nil)) },
        { (request: URLRequest) async throws -> (Data, URLResponse) in
            withUnsafeCurrentTask { $0?.cancel() }
            return (Data(), HTTPURLResponse(url: request.url!, statusCode: 204, httpVersion: nil, headerFields: nil)!)
        }
    ] as [@Sendable (URLRequest) async throws -> (Data, URLResponse)] {
        let client = try PortainerContainerLifecycleClient(address: lifecycleAddress, credentials: lifecycleCredentials, http: http)
        let task = Task { try await client.performAction(.restart, in: lifecycleEnvironment, containerID: lifecycleID) }
        await #expect(throws: ContainerLifecycleError.unknownOutcome) { try await task.value }
    }
}

@Test func lostRestartResponseDoesNotRetry() async throws {
    actor LostResponse {
        private(set) var calls = 0

        func send() throws -> (Data, URLResponse) {
            calls += 1
            throw URLError(.timedOut)
        }
    }
    let transport = LostResponse()
    let client = try PortainerContainerLifecycleClient(address: lifecycleAddress, credentials: lifecycleCredentials) { _ in
        try await transport.send()
    }
    await #expect(throws: ContainerLifecycleError.unknownOutcome) {
        try await client.performAction(.restart, in: lifecycleEnvironment, containerID: lifecycleID)
    }
    #expect(await transport.calls == 1)
}
