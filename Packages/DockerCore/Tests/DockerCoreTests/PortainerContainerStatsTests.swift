@testable import DockerCore
import Foundation
import Testing

private func statsEnvironment() throws -> PortainerEnvironment {
    try #require(PortainerEnvironmentDiscovery.decode(from: Data(#"[{"Id":42,"Name":"Local","Type":1,"Status":1}]"#.utf8)).environments.first)
}

@Test func statsSnapshotUsesProxyAndCalculatesCounters() async throws {
    let fixture = #"""
    {"cpu_stats":{"cpu_usage":{"total_usage":300},"system_cpu_usage":1000,"online_cpus":2},
     "precpu_stats":{"cpu_usage":{"total_usage":100},"system_cpu_usage":500},
     "memory_stats":{"usage":1000,"limit":2000,"stats":{"inactive_file":100,"cache":200}},
     "networks":{"eth0":{"rx_bytes":10,"tx_bytes":20},"eth1":{"rx_bytes":30,"tx_bytes":40}},
     "blkio_stats":{"io_service_bytes_recursive":[{"op":"Read","value":5},{"op":"READ","value":7},{"op":"Write","value":9}]}}
    """#
    let client = PortainerInventoryClient(address: ServerAddress("https://example.com/proxy/")!) { url in
        #expect(url.absoluteString == "https://example.com/proxy/api/endpoints/42/docker/containers/abc123/stats?stream=0")
        return Data(fixture.utf8)
    }
    let stats = try await client.fetchStats(in: statsEnvironment(), containerID: "abc123")
    #expect(stats.cpuPercent == 80)
    #expect(stats.memoryUsageBytes == 900 && stats.memoryLimitBytes == 2000)
    #expect(stats.networkRxBytes == 40 && stats.networkTxBytes == 60)
    #expect(stats.blockReadBytes == 12 && stats.blockWriteBytes == 9)
    let timestamp = Date(timeIntervalSince1970: 123)
    let sample = try ContainerStats(data: Data(fixture.utf8), capturedAt: timestamp)
    #expect(sample.capturedAt == timestamp)
}

@Test func statsMissingAndOverflowCountersAreUnavailable() async throws {
    let fixture = #"""
    {"cpu_stats":{"cpu_usage":{"total_usage":5,"percpu_usage":[1,2]},"system_cpu_usage":10},
     "precpu_stats":{"cpu_usage":{"total_usage":6},"system_cpu_usage":10},
     "memory_stats":{"usage":10,"stats":{"cache":20}},
     "networks":{"a":{"rx_bytes":18446744073709551615,"tx_bytes":1},"b":{"rx_bytes":1}},
     "blkio_stats":{"io_service_bytes_recursive":[{"op":"read","value":18446744073709551615},{"op":"read","value":1},{"op":"write"}]}}
    """#
    let client = PortainerInventoryClient(address: ServerAddress("https://example.com")!) { _ in Data(fixture.utf8) }
    let stats = try await client.fetchStats(in: statsEnvironment(), containerID: "a")
    #expect(stats.cpuPercent == nil && stats.memoryUsageBytes == 10 && stats.memoryLimitBytes == 0)
    #expect(stats.networkRxBytes == nil && stats.networkTxBytes == nil)
    #expect(stats.blockReadBytes == nil && stats.blockWriteBytes == nil)
    let empty = PortainerInventoryClient(address: ServerAddress("https://example.com")!) { _ in Data("{}".utf8) }
    let missing = try await empty.fetchStats(in: statsEnvironment(), containerID: "a")
    #expect(missing.cpuPercent == nil && missing.memoryUsageBytes == nil && missing.networkRxBytes == nil && missing.blockReadBytes == nil)
}

@Test func statsPathValidationAndErrors() async throws {
    let environment = try statsEnvironment()
    let client = PortainerInventoryClient(address: ServerAddress("https://example.com")!) { _ in
        Issue.record("Invalid path reached transport")
        throw URLError(.badURL)
    }
    for id in ["", "..", "../abc", "abc%2fdef", "abc?x", "ABC", String(repeating: "a", count: 65), "é"] {
        await #expect(throws: PortainerContainerPathError.invalidContainerID) {
            try await client.fetchStats(in: environment, containerID: id)
        }
    }
    await #expect(throws: PortainerContainerPathError.invalidResource) {
        try await client.containerData(in: environment, containerID: "abc", resource: "../logs", query: [])
    }
    let offline = PortainerInventoryClient(address: ServerAddress("https://example.com")!) { _ in throw URLError(.notConnectedToInternet) }
    await #expect(throws: URLError(.notConnectedToInternet)) { try await offline.fetchStats(in: environment, containerID: "abc") }
    let malformed = PortainerInventoryClient(address: ServerAddress("https://example.com")!) { _ in Data("{".utf8) }
    await #expect(throws: DecodingError.self) { try await malformed.fetchStats(in: environment, containerID: "abc") }
    let cancelled = PortainerInventoryClient(address: ServerAddress("https://example.com")!) { _ in
        withUnsafeCurrentTask { $0?.cancel() }
        return Data("{}".utf8)
    }
    let task = Task { try await cancelled.fetchStats(in: environment, containerID: "abc") }
    await #expect(throws: CancellationError.self) { try await task.value }
}

@Test func statsCPUFallbackAndSharedLogsPath() async throws {
    let environment = try statsEnvironment()
    let client = PortainerInventoryClient(address: ServerAddress("https://example.com/base")!) { url in
        if url.path.hasSuffix("/logs") {
            #expect(url.absoluteString == "https://example.com/base/api/endpoints/42/docker/containers/abc/logs?tail=10")
            return Data("logs".utf8)
        }
        return Data(#"{"cpu_stats":{"cpu_usage":{"total_usage":20,"percpu_usage":[1,2]},"system_cpu_usage":100},"precpu_stats":{"cpu_usage":{"total_usage":10},"system_cpu_usage":60},"memory_stats":{"usage":100,"stats":{"cache":25}}}"#.utf8)
    }
    let stats = try await client.fetchStats(in: environment, containerID: "abc")
    #expect(stats.cpuPercent == 50 && stats.memoryUsageBytes == 75)
    let data = try await client.containerData(in: environment, containerID: "abc", resource: "logs", query: [URLQueryItem(name: "tail", value: "10")])
    #expect(data == Data("logs".utf8))
}

@Test func statsHTTPFailureAndEarlyCancellation() async throws {
    let environment = try statsEnvironment()
    let address = ServerAddress("https://example.com")!
    let client = PortainerInventoryClient(http: { request in
        (Data(), HTTPURLResponse(url: request.url!, statusCode: 403, httpVersion: nil, headerFields: nil)!)
    }, address: address)
    await #expect(throws: PortainerInventoryHTTPError.authenticationFailed(statusCode: 403)) {
        try await client.fetchStats(in: environment, containerID: "abc")
    }
    let cancelled = PortainerInventoryClient(address: address) { _ in
        Issue.record("Transport should not run after cancellation")
        return Data("{}".utf8)
    }
    let task = Task {
        withUnsafeCurrentTask { $0?.cancel() }
        return try await cancelled.fetchStats(in: environment, containerID: "abc")
    }
    await #expect(throws: CancellationError.self) { try await task.value }
}

@Test func statsCounterTotalsDistinguishAbsentZeroAndInvalid() throws {
    func sample(_ json: String) throws -> ContainerStats {
        try ContainerStats(data: Data(json.utf8), capturedAt: Date(timeIntervalSince1970: 0))
    }

    for json in ["{}", #"{"networks":{},"blkio_stats":{"io_service_bytes_recursive":[]}}"#,
                 #"{"blkio_stats":{"io_service_bytes_recursive":[{"op":"Other","value":0},{"value":1}]}}"#] {
        let stats = try sample(json)
        #expect(stats.networkRxBytes == nil && stats.networkTxBytes == nil)
        #expect(stats.blockReadBytes == nil && stats.blockWriteBytes == nil)
    }

    let zero = try sample(#"{"networks":{"a":{"rx_bytes":0,"tx_bytes":0}},"blkio_stats":{"io_service_bytes_recursive":[{"op":"rEaD","value":0},{"op":"WRITE","value":0},{"op":"other"}]}}"#)
    #expect(zero.networkRxBytes == 0 && zero.networkTxBytes == 0)
    #expect(zero.blockReadBytes == 0 && zero.blockWriteBytes == 0)

    let missing = try sample(#"{"networks":{"a":{"rx_bytes":3,"tx_bytes":4},"b":{"tx_bytes":5}},"blkio_stats":{"io_service_bytes_recursive":[{"op":"READ"},{"op":"read","value":1},{"op":"wRiTe","value":7},{"op":"other"}]}}"#)
    #expect(missing.networkRxBytes == nil && missing.networkTxBytes == 9)
    #expect(missing.blockReadBytes == nil && missing.blockWriteBytes == 7)

    let overflow = try sample(#"{"networks":{"a":{"rx_bytes":2,"tx_bytes":18446744073709551615},"b":{"rx_bytes":3,"tx_bytes":1}},"blkio_stats":{"io_service_bytes_recursive":[{"op":"read","value":4},{"op":"WRITE","value":18446744073709551615},{"op":"write","value":1}]}}"#)
    #expect(overflow.networkRxBytes == 5 && overflow.networkTxBytes == nil)
    #expect(overflow.blockReadBytes == 4 && overflow.blockWriteBytes == nil)
}
