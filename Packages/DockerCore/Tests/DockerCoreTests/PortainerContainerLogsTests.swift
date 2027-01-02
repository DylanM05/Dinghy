@testable import DockerCore
import Foundation
import Testing

private func logsEnvironment() throws -> PortainerEnvironment {
    try #require(PortainerEnvironmentDiscovery.decode(from: Data(#"[{"Id":42,"Name":"Local","Type":1,"Status":1}]"#.utf8)).environments.first)
}

private func frame(_ stream: UInt8, _ text: String) -> Data {
    let payload = Array(text.utf8)
    let n = payload.count
    return Data([stream, 0, 0, 0, UInt8((n >> 24) & 255), UInt8((n >> 16) & 255), UInt8((n >> 8) & 255), UInt8(n & 255)] + payload)
}

@Test func recentLogsRequestAndRedaction() async throws {
    let client = PortainerInventoryClient(address: ServerAddress("https://example.com/proxy")!) { url in
        #expect(url.absoluteString == "https://example.com/proxy/api/endpoints/42/docker/containers/abc/logs?follow=0&stdout=1&stderr=1&timestamps=1&tail=500")
        return Data("2024-01-01T00:00:00Z Authorization: Bearer secret\n\u{1b}[31mPASSWORD\u{1b}[0m=\"hello world\" token='abc def' x-api-key=key\n".utf8)
    }
    let lines = try await client.fetchRecentLogs(in: logsEnvironment(), containerID: "abc", tail: 999)
    #expect(lines.count == 2 && lines.allSatisfy { $0.stream == .combined })
    #expect(lines[0].text == "2024-01-01T00:00:00Z Authorization: [REDACTED]")
    #expect(lines[1].text == "PASSWORD=[REDACTED]")
}

@Test func recentLogsJoinsFramesPerStreamAndClamps() async throws {
    let client = PortainerInventoryClient(address: ServerAddress("https://example.com")!) { url in
        #expect(url.query?.contains("tail=1") == true)
        return frame(1, "hel") + frame(2, "err\n") + frame(1, "lo\n")
    }
    let lines = try await client.fetchRecentLogs(in: logsEnvironment(), containerID: "a", tail: 0)
    #expect(lines == [ContainerLogLine(stream: .stdout, text: "hello")])
}

@Test func recentLogsRejectsMalformedAndOversizeAndHidesErrors() async throws {
    let environment = try logsEnvironment()
    let address = ServerAddress("https://example.com")!
    for body in [Data([1, 0, 1, 0, 0, 0, 0, 3, 111, 107, 10]), Data([1, 0, 0]), Data([1, 0, 0, 0, 0, 0, 0, 4, 65]), frame(1, "ok\n") + Data([3, 0, 0, 0, 0, 0, 0, 0]), Data([3, 0, 0, 0, 0, 0, 0, 0])] {
        let client = PortainerInventoryClient(address: address) { _ in body }
        await #expect(throws: ContainerLogsError.malformedResponse) { try await client.fetchRecentLogs(in: environment, containerID: "a") }
    }
    let large = PortainerInventoryClient(address: address) { _ in Data(repeating: 65, count: 1_048_577) }
    await #expect(throws: ContainerLogsError.responseTooLarge) { try await large.fetchRecentLogs(in: environment, containerID: "a") }
    let failed = PortainerInventoryClient(address: address) { _ in throw URLError(.badServerResponse) }
    await #expect(throws: ContainerLogsError.unavailable) { try await failed.fetchRecentLogs(in: environment, containerID: "a") }
    await #expect(throws: ContainerLogsError.invalidContainerID) { try await failed.fetchRecentLogs(in: environment, containerID: "../secret") }
}

@Test func recentLogsKeepLastLinesInWireOrder() async throws {
    let client = PortainerInventoryClient(address: ServerAddress("https://example.com")!) { _ in
        frame(1, "old\nolder\n") + frame(2, "partial") + frame(1, "new\r\nlast")
    }
    let lines = try await client.fetchRecentLogs(in: logsEnvironment(), containerID: "abc", tail: 3)
    #expect(lines.map(\.text) == ["partial", "new", "last"])
    #expect(lines.map(\.stream) == [.stderr, .stdout, .stdout])
}

@Test func recentLogsRedactSplitSecretsAndRespectCancellation() async throws {
    let address = ServerAddress("https://example.com")!
    let client = PortainerInventoryClient(address: address) { _ in
        frame(1, "pass") + frame(1, #"word="a\" b" token='unfinished value"#)
    }
    let lines = try await client.fetchRecentLogs(in: logsEnvironment(), containerID: "abc")
    #expect(lines.first?.text == "password=[REDACTED]")
    let cancelled = PortainerInventoryClient(address: address) { _ in
        withUnsafeCurrentTask { $0?.cancel() }
        return Data("discard".utf8)
    }
    let task = Task { try await cancelled.fetchRecentLogs(in: logsEnvironment(), containerID: "abc") }
    await #expect(throws: CancellationError.self) { try await task.value }
}

@Test func recentLogsMaskAdjacentAndTruncatedCredentials() async throws {
    let client = PortainerInventoryClient(address: ServerAddress("https://example.com")!) { _ in
        Data("password= Authorization: Bearer example-token\nx-api-key=example\ntoken=example\npassword=\"abc def\\".utf8)
    }
    let lines = try await client.fetchRecentLogs(in: logsEnvironment(), containerID: "abc")
    #expect(lines.map(\.text) == [
        "password= [REDACTED]", "x-api-key=[REDACTED]", "token=[REDACTED]", "password=[REDACTED]"
    ])
}

@Test func recentLogsRecognizeTTYControlsAndCharacterSetEscapes() async throws {
    let client = PortainerInventoryClient(address: ServerAddress("https://example.com")!) { _ in
        Data("\u{1}plain\npass\u{1b}(Bword=example\npass\u{9b}31mword=example".utf8)
    }
    let lines = try await client.fetchRecentLogs(in: logsEnvironment(), containerID: "abc")
    #expect(lines.map(\.text) == ["\u{1}plain", "password=[REDACTED]", "password=[REDACTED]"])
}
