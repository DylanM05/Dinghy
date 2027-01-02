import Foundation

/// Fixed snapshots for the offline dashboard.
public enum DemoActivity {
    public static let metrics = ContainerStats(
        cpuPercent: 12.5, memoryUsageBytes: 134_217_728, memoryLimitBytes: 1_073_741_824,
        capturedAt: Date(timeIntervalSince1970: 1_704_067_200),
        networkRxBytes: 1_200_000, networkTxBytes: 700_000,
        blockReadBytes: 4_200_000, blockWriteBytes: 900_000
    )
    public static func metrics(at date: Date) -> ContainerStats {
        let seconds = max(0, min(date.timeIntervalSince1970, 4_000_000_000))
        let ticks = UInt64(seconds * 1_000)
        return ContainerStats(
            cpuPercent: metrics.cpuPercent, memoryUsageBytes: metrics.memoryUsageBytes,
            memoryLimitBytes: metrics.memoryLimitBytes, capturedAt: date,
            networkRxBytes: 1_200_000 + ticks * 128, networkTxBytes: 700_000 + ticks * 48,
            blockReadBytes: 4_200_000 + ticks * 64, blockWriteBytes: 900_000 + ticks * 16
        )
    }

    public static let logs = [
        ContainerLogLine(stream: .stdout, text: "2024-01-01T00:00:00Z Service started"),
        ContainerLogLine(stream: .stderr, text: "2024-01-01T00:01:00Z Slow response from upstream")
    ]
}
