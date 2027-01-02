import Foundation

/// Synthetic snapshots for the offline dashboard.
public enum DemoActivity {
    public static let metrics = ContainerStats(
        cpuPercent: 12.5, memoryUsageBytes: 134_217_728, memoryLimitBytes: 1_073_741_824,
        capturedAt: Date(timeIntervalSince1970: 1_704_067_200),
        networkRxBytes: 1_200_000, networkTxBytes: 700_000,
        blockReadBytes: 4_200_000, blockWriteBytes: 900_000
    )

    private static let startedAt = Date()

    public static func currentMetrics() -> ContainerStats {
        let start = startedAt
        return metrics(after: Date().timeIntervalSince(start))
    }

    static func metrics(after elapsed: TimeInterval) -> ContainerStats {
        let seconds = elapsed.isFinite ? min(max(elapsed, 0), 4_000_000_000) : 0
        let ticks = UInt64(seconds * 1_000)
        return ContainerStats(
            cpuPercent: metrics.cpuPercent, memoryUsageBytes: metrics.memoryUsageBytes,
            memoryLimitBytes: metrics.memoryLimitBytes, capturedAt: metrics.capturedAt.addingTimeInterval(seconds),
            networkRxBytes: metrics.networkRxBytes.map { $0 + ticks * 128 },
            networkTxBytes: metrics.networkTxBytes.map { $0 + ticks * 48 },
            blockReadBytes: metrics.blockReadBytes.map { $0 + ticks * 64 },
            blockWriteBytes: metrics.blockWriteBytes.map { $0 + ticks * 16 }
        )
    }

    public static let inspection = ContainerInspection(
        restartPolicy: "unless-stopped", isTTY: false, networkNames: ["media"],
        mountDestinations: ["/config", "/media"], memoryLimitBytes: 1_073_741_824,
        exitCode: nil, oomKilled: nil, state: .running
    )

    public static let logs = [
        ContainerLogLine(stream: .stdout, text: "2024-01-01T00:00:00Z Service started"),
        ContainerLogLine(stream: .stderr, text: "2024-01-01T00:01:00Z Slow response from upstream")
    ]
}
