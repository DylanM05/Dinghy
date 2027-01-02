import DockerCore
import SwiftUI

enum ContainerActivitySource: Sendable {
    case demo
    case connected(PortainerInventoryClient, PortainerEnvironment)
}

private struct LogEntry: Sendable {
    let source: String
    let text: String
}

struct ContainerDetailView: View {
    let container: ContainerSummary
    let source: ContainerActivitySource

    var body: some View {
        List {
            Section {
                LabeledContent("State", value: container.state.displayName)
                LabeledContent("Health", value: container.health == .none ? "Not available" : container.health.rawValue.capitalized)
                if let reason = container.faultReason {
                    LabeledContent("Fault", value: reason)
                }
            }
            Section("Activity") {
                NavigationLink("View metrics") { ContainerMetricsView(container: container, source: source) }
                NavigationLink("View recent logs") { ContainerLogsView(container: container, source: source) }
            }
            Section("Details") {
                LabeledContent("Image", value: container.image)
                LabeledContent("ID", value: container.id)
                if let created = container.createdAt {
                    LabeledContent("Created", value: created.formatted(date: .abbreviated, time: .shortened))
                }
                if let project = container.stackName, !project.isEmpty {
                    LabeledContent("Compose project", value: project)
                }
                if let service = container.serviceName, !service.isEmpty {
                    LabeledContent("Compose service", value: service)
                }
                if !container.ports.isEmpty {
                    LabeledContent("Ports", value: container.ports.map(\.formatted).joined(separator: ", "))
                }
            }
            .textSelection(.enabled)
        }
        .navigationTitle(container.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct ContainerMetricsView: View {
    let container: ContainerSummary
    let source: ContainerActivitySource
    @State private var state = ActivityLoadState<ContainerStats>()
    @State private var request = 0

    var body: some View {
        List {
            if state.loading { ProgressView("Loading metrics") }
            if state.failed { Text("Could not load metrics. Try again. Previously loaded data remains visible."); Button("Retry") { request += 1 } }
            if let stats = state.value {
                Section("Snapshot") {
                    LabeledContent("Captured", value: stats.capturedAt.formatted())
                    LabeledContent("CPU", value: stats.cpuPercent.map { String(format: "%.2f%%", $0) } ?? "Not available")
                    LabeledContent("Memory usage", value: bytes(stats.memoryUsageBytes))
                    LabeledContent("Memory limit", value: stats.memoryLimitBytes == 0 ? "Not available" : bytes(stats.memoryLimitBytes))
                    LabeledContent("Network received", value: bytes(stats.networkRxBytes))
                    LabeledContent("Network sent", value: bytes(stats.networkTxBytes))
                    LabeledContent("Block read", value: bytes(stats.blockReadBytes))
                    LabeledContent("Block written", value: bytes(stats.blockWriteBytes))
                }
                Section { Text("Network and block values are cumulative counters.").font(.footnote).foregroundStyle(.secondary) }
            }
        }
        .navigationTitle("Metrics")
        .toolbar { Button("Refresh", systemImage: "arrow.clockwise") { request += 1 } }
        .task(id: request) {
            await state.load { [source, container] in
                switch source {
                case .connected(let client, let environment):
                    return try await client.fetchStats(in: environment, containerID: container.id)
                case .demo:
                    return try JSONDecoder().decode(ContainerStats.self, from: Data(#"{"cpuPercent":12.5,"memoryUsageBytes":134217728,"memoryLimitBytes":1073741824,"capturedAt":725803200,"networkRxBytes":1200000,"networkTxBytes":700000,"blockReadBytes":4200000,"blockWriteBytes":900000}"#.utf8))
                }
            }
        }
        .onDisappear { state.cancel() }
    }

    private func bytes(_ value: UInt64?) -> String {
        guard let value else { return "Not available" }
        return ByteCountFormatter.string(fromByteCount: Int64(clamping: value), countStyle: .binary)
    }
}

private struct ContainerLogsView: View {
    let container: ContainerSummary
    let source: ContainerActivitySource
    @State private var state = ActivityLoadState<[LogEntry]>()
    @State private var request = 0

    var body: some View {
        List {
            Section { Text("Logs may contain sensitive information. Review them before sharing.").font(.footnote).foregroundStyle(.secondary) }
            if state.loading { ProgressView("Loading recent logs") }
            if state.failed { Text("Could not load recent logs. Try again. Previously loaded data remains visible."); Button("Retry") { request += 1 } }
            if let lines = state.value {
                if lines.isEmpty {
                    Text("No recent logs.").foregroundStyle(.secondary)
                } else {
                    Section("Recent logs") {
                        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(line.source).font(.caption).foregroundStyle(.secondary)
                                Text(verbatim: line.text).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Recent logs")
        .toolbar { Button("Refresh", systemImage: "arrow.clockwise") { request += 1 } }
        .task(id: request) {
            await state.load { [source, container] in
                switch source {
                case .connected(let client, let environment):
                    return try await client.fetchRecentLogs(in: environment, containerID: container.id).map {
                        LogEntry(source: $0.stream.rawValue, text: $0.text)
                    }
                case .demo:
                    return [LogEntry(source: "stdout", text: "2024-01-01T12:00:00Z Service started (demo sample)"),
                            LogEntry(source: "stderr", text: "2024-01-01T12:01:00Z Example warning (demo sample)")]
                }
            }
        }
        .onDisappear { state.cancel() }
    }
}
