import DockerCore
import SwiftUI

enum ContainerActivitySource: Sendable {
    case demo
    case connected(PortainerInventoryClient, PortainerEnvironment)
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
                NavigationLink("View metrics") { metrics }
                NavigationLink("View recent logs") { RecentLogsView(container: container, source: source) }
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

    private var metrics: some View {
        ActivitySnapshot(title: "Metrics", container: container.name, source: source) { [source, container] in
            switch source {
            case .demo: return DemoActivity.metrics
            case .connected(let client, let environment):
                return try await client.fetchStats(in: environment, containerID: container.id)
            }
        } content: { stats in
            Section("Snapshot") {
                LabeledContent("Captured", value: stats.capturedAt.formatted())
                LabeledContent("CPU", value: stats.cpuPercent.map {
                    ($0 / 100).formatted(.percent.precision(.fractionLength(0...2)))
                } ?? "Not available")
                LabeledContent("Memory usage", value: bytes(stats.memoryUsageBytes))
                LabeledContent("Memory limit", value: stats.memoryLimitBytes == 0 ? "Not available" : bytes(stats.memoryLimitBytes))
            }
            Section("Cumulative I/O") {
                LabeledContent("Network received", value: bytes(stats.networkRxBytes))
                LabeledContent("Network sent", value: bytes(stats.networkTxBytes))
                LabeledContent("Disk read", value: bytes(stats.blockReadBytes))
                LabeledContent("Disk written", value: bytes(stats.blockWriteBytes))
            }
        }
    }

    private func bytes(_ value: UInt64?) -> String {
        guard let value else { return "Not available" }
        guard let count = Int64(exactly: value) else { return "\(value.formatted()) bytes" }
        return ByteCountFormatter.string(fromByteCount: count, countStyle: .binary)
    }
}

private struct RecentLogsView: View {
    let container: ContainerSummary
    let source: ContainerActivitySource
    @State private var query = LogFilterQuery()

    var body: some View {
        ActivitySnapshot(title: "Recent logs", container: container.name, source: source) { [source, container] in
            switch source {
            case .demo: return DemoActivity.logs
            case .connected(let client, let environment):
                return try await client.fetchRecentLogs(in: environment, containerID: container.id)
            }
        } content: { lines in
            let filtered = LogFilterEngine.filter(lines, query: query)
            Section("Filter logs") {
                TextField("Search logs", text: $query.searchText)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                Picker("Stream", selection: $query.stream) {
                    Text("All").tag(nil as ContainerLogStream?)
                    Text("stdout").tag(ContainerLogStream?.some(.stdout))
                    Text("stderr").tag(ContainerLogStream?.some(.stderr))
                    Text("combined").tag(ContainerLogStream?.some(.combined))
                }
            }
            if lines.isEmpty {
                ContentUnavailableView("No recent logs", systemImage: "text.alignleft")
            } else {
                Text("Logs may contain sensitive information. Review them before sharing.")
                    .font(.footnote).foregroundStyle(.secondary)
                if filtered.isEmpty {
                    ContentUnavailableView {
                        Label("No matching logs", systemImage: "magnifyingglass")
                    } actions: {
                        Button("Clear filters") { query = LogFilterQuery() }
                    }
                } else {
                    Section {
                        ForEach(filtered.indices, id: \.self) { index in
                            let line = filtered[index]
                            VStack(alignment: .leading, spacing: 4) {
                                Text(line.stream.rawValue).font(.caption).foregroundStyle(.secondary)
                                Text(verbatim: line.text).font(.system(.callout, design: .monospaced))
                                    .textSelection(.enabled)
                            }
                        }
                    }
                }
            }
        }
    }
}

private struct ActivitySnapshot<Value: Sendable, Content: View>: View {
    let title: String
    let container: String
    let source: ContainerActivitySource
    let fetch: @Sendable () async throws -> Value
    @ViewBuilder let content: (Value) -> Content
    @State private var state = ActivityLoadState<Value>()
    @State private var request = 0

    var body: some View {
        List {
            Section {
                if state.loading { ProgressView("Loading…") }
                if state.failed {
                    Text(state.value == nil ? "Could not load data." : "Refresh failed. Showing the previous snapshot.")
                    Button("Retry") { request += 1 }
                }
            } header: {
                if case .demo = source { Text("Demo · \(container)") } else { Text(container) }
            }
            if let value = state.value { content(value) }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("Refresh", systemImage: "arrow.clockwise") { request += 1 }
                .disabled(state.loading)
        }
        .task(id: request) { await state.load(fetch) }
        .onDisappear { state.cancel() }
    }
}
