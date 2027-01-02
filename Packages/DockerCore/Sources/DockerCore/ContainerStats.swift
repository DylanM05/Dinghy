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
        var rx = CounterTotal()
        var tx = CounterTotal()
        for network in raw.networks?.values ?? [:].values {
            rx.add(network.rx_bytes)
            tx.add(network.tx_bytes)
        }
        var read = CounterTotal()
        var write = CounterTotal()
        for entry in raw.blkio_stats?.io_service_bytes_recursive ?? [] {
            switch entry.op?.lowercased() {
            case "read": read.add(entry.value)
            case "write": write.add(entry.value)
            default: break
            }
        }
        self.init(cpuPercent: cpu, memoryUsageBytes: memory,
                  memoryLimitBytes: raw.memory_stats?.limit ?? 0, capturedAt: capturedAt,
                  networkRxBytes: rx.value, networkTxBytes: tx.value,
                  blockReadBytes: read.value, blockWriteBytes: write.value)
    }
}

private struct CounterTotal {
    private var total: UInt64 = 0
    private var seen = false
    private var valid = true

    mutating func add(_ value: UInt64?) {
        seen = true
        guard valid, let value else {
            valid = false
            return
        }
        let result = total.addingReportingOverflow(value)
        total = result.partialValue
        valid = !result.overflow
    }

    var value: UInt64? { seen && valid ? total : nil }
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
