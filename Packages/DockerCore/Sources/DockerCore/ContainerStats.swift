import Foundation

/// A single Docker stats sample. Byte counters are cumulative.
public struct ContainerStats: Codable, Hashable, Sendable {
    public let cpuPercent: Double?
    public let memoryUsageBytes: UInt64?
    public let memoryLimitBytes: UInt64
    public let capturedAt: Date
    public let networkRxBytes: UInt64?
    public let networkTxBytes: UInt64?
    public let blockReadBytes: UInt64?
    public let blockWriteBytes: UInt64?
}

public extension PortainerInventoryClient {
    func fetchStats(in environment: PortainerEnvironment, containerID: String) async throws -> ContainerStats {
        let data = try await containerData(in: environment, containerID: containerID, resource: "stats",
                                           query: [URLQueryItem(name: "stream", value: "0")])
        return try ContainerStats(data: data, capturedAt: Date())
    }
}

extension ContainerStats {
    init(data: Data, capturedAt: Date) throws {
        let raw = try JSONDecoder().decode(RawStats.self, from: data)
        let cpu: Double? = {
            guard let total = raw.cpu_stats?.cpu_usage?.total_usage,
                  let previous = raw.precpu_stats?.cpu_usage?.total_usage,
                  let system = raw.cpu_stats?.system_cpu_usage,
                  let previousSystem = raw.precpu_stats?.system_cpu_usage,
                  let cpus = raw.cpu_stats?.online_cpus ?? raw.cpu_stats?.cpu_usage?.percpu_usage?.count,
                  cpus > 0, system > previousSystem, total >= previous else { return nil }
            return Double(total - previous) / Double(system - previousSystem) * Double(cpus) * 100
        }()
        let cache = raw.memory_stats?.stats?.inactive_file ?? raw.memory_stats?.stats?.cache ?? 0
        let memory = raw.memory_stats?.usage.map { $0 >= cache ? $0 - cache : $0 }
        func network(_ key: KeyPath<RawStats.Network, UInt64?>) -> UInt64? {
            guard let networks = raw.networks, !networks.isEmpty else { return nil }
            let values = networks.values.compactMap { $0[keyPath: key] }
            return values.count == networks.count ? checkedSum(values) : nil
        }
        func block(_ operation: String) -> UInt64? {
            guard let entries = raw.blkio_stats?.io_service_bytes_recursive else { return nil }
            let matching = entries.filter { $0.op?.lowercased() == operation }
            let values = matching.compactMap(\.value)
            return !matching.isEmpty && values.count == matching.count ? checkedSum(values) : nil
        }
        self.init(cpuPercent: cpu, memoryUsageBytes: memory,
                              memoryLimitBytes: raw.memory_stats?.limit ?? 0, capturedAt: capturedAt,
                              networkRxBytes: network(\.rx_bytes), networkTxBytes: network(\.tx_bytes),
                              blockReadBytes: block("read"), blockWriteBytes: block("write"))
    }
}

private func checkedSum(_ values: [UInt64]) -> UInt64? {
    var total: UInt64 = 0
    for value in values {
        let result = total.addingReportingOverflow(value)
        guard !result.overflow else { return nil }
        total = result.partialValue
    }
    return total
}

private struct RawStats: Decodable {
    struct CPU: Decodable {
        struct Usage: Decodable { let total_usage: UInt64?; let percpu_usage: [UInt64]? }
        let cpu_usage: Usage?
        let system_cpu_usage: UInt64?
        let online_cpus: Int?
    }
    struct Memory: Decodable {
        struct Detail: Decodable { let cache: UInt64?; let inactive_file: UInt64? }
        let usage: UInt64?
        let limit: UInt64?
        let stats: Detail?
    }
    struct Network: Decodable { let rx_bytes: UInt64?; let tx_bytes: UInt64? }
    struct Block: Decodable {
        struct Entry: Decodable { let op: String?; let value: UInt64? }
        let io_service_bytes_recursive: [Entry]?
    }
    let cpu_stats: CPU?
    let precpu_stats: CPU?
    let memory_stats: Memory?
    let networks: [String: Network]?
    let blkio_stats: Block?
}
