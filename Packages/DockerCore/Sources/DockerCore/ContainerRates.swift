import Foundation

public struct ContainerRates: Equatable, Sendable {
    public let networkRxPerSecond: Double?
    public let networkTxPerSecond: Double?
    public let blockReadPerSecond: Double?
    public let blockWritePerSecond: Double?

    public static func between(_ earlier: ContainerStats, _ later: ContainerStats) -> ContainerRates {
        let elapsed = later.capturedAt.timeIntervalSince(earlier.capturedAt)
        func rate(_ before: UInt64?, _ after: UInt64?) -> Double? {
            guard elapsed.isFinite, elapsed > 0, let before, let after, after >= before else { return nil }
            let value = Double(after - before) / elapsed
            return value.isFinite ? value : nil
        }

        return ContainerRates(
            networkRxPerSecond: rate(earlier.networkRxBytes, later.networkRxBytes),
            networkTxPerSecond: rate(earlier.networkTxBytes, later.networkTxBytes),
            blockReadPerSecond: rate(earlier.blockReadBytes, later.blockReadBytes),
            blockWritePerSecond: rate(earlier.blockWriteBytes, later.blockWriteBytes)
        )
    }
}

/// A successful metrics sample and rates since the preceding successful sample.
public struct ContainerMetricsSnapshot: Sendable {
    public let stats: ContainerStats
    public let rates: ContainerRates?

    public init(stats: ContainerStats, previous: ContainerMetricsSnapshot? = nil) {
        self.stats = stats
        self.rates = previous.map { ContainerRates.between($0.stats, stats) }
    }
}
