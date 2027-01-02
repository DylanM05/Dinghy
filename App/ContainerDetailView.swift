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
                NavigationLink("View runtime details") { runtimeDetails }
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

    private var runtimeDetails: some View {
        ActivitySnapshot(title: "Runtime details", container: container.name, source: source) { [source, container] in
            switch source {
            case .demo: return DemoActivity.inspection
            case .connected(let client, let environment):
                return try await client.inspectContainer(in: environment, containerID: container.id)
            }
        } content: { inspection in
            Section("Configuration") {
                LabeledContent("Restart policy", value: inspection.restartPolicy)
                LabeledContent("TTY", value: inspection.isTTY ? "Enabled" : "Disabled")
                LabeledContent("Memory limit", value: inspection.memoryLimitBytes.map { bytes($0) } ?? "Not set or unavailable")
                LabeledContent("Networks", value: inspection.networkNames.isEmpty ? "None" : inspection.networkNames.joined(separator: ", "))
            }
            Section("Mount destinations") {
                if inspection.mountDestinations.isEmpty {
                    Text("None")
                } else {
                    ForEach(inspection.mountDestinations.indices, id: \.self) { index in
                        Text(verbatim: inspection.mountDestinations[index])
                    }
                }
            }
            if let exit = inspection.exitInformation(for: container.state), exit.code != nil || exit.oomKilled != nil {
                Section {
                    if let code = exit.code { LabeledContent("Exit code", value: String(code)) }
                    if let killed = exit.oomKilled { LabeledContent("Out of memory", value: killed ? "Yes" : "No") }
                } header: {
                    Text("Last reported exit")
                } footer: {
                    Text("Based on the container state when this screen was opened.")
                }
            }
        }
    }

    private var metrics: some View {
        ActivitySnapshot(title: "Metrics", container: container.name, source: source) { [source, container] in
            switch source {
            case .demo: return ContainerMetricsSnapshot(stats: DemoActivity.currentMetrics())
            case .connected(let client, let environment):
                return ContainerMetricsSnapshot(stats: try await client.fetchStats(in: environment, containerID: container.id))
            }
        } combine: { previous, current in
            ContainerMetricsSnapshot(stats: current.stats, previous: previous)
        } content: { snapshot in
            let stats = snapshot.stats
            Section("Snapshot") {
                LabeledContent("Captured", value: stats.capturedAt.formatted())
                LabeledContent("CPU", value: stats.cpuPercent.map {
                    ($0 / 100).formatted(.percent.precision(.fractionLength(0...2)))
                } ?? "Not available")
                LabeledContent("Memory usage", value: bytes(stats.memoryUsageBytes))
                LabeledContent("Memory limit", value: stats.memoryLimitBytes == 0 ? "Not available" : bytes(stats.memoryLimitBytes))
            }
            Section("Transfer rates") {
                if let rates = snapshot.rates {
                    LabeledContent("Network received", value: rate(rates.networkRxPerSecond))
                    LabeledContent("Network sent", value: rate(rates.networkTxPerSecond))
                    LabeledContent("Disk read", value: rate(rates.blockReadPerSecond))
                    LabeledContent("Disk written", value: rate(rates.blockWritePerSecond))
                } else {
                    Text("Refresh to calculate rates between samples.")
                        .foregroundStyle(.secondary)
                }
            }
            Section("Cumulative I/O") {
                LabeledContent("Network received", value: bytes(stats.networkRxBytes))
                LabeledContent("Network sent", value: bytes(stats.networkTxBytes))
                LabeledContent("Disk read", value: bytes(stats.blockReadBytes))
                LabeledContent("Disk written", value: bytes(stats.blockWriteBytes))
            }
        }
    }

    private func rate(_ value: Double?) -> String {
        guard let value, value.isFinite, value >= 0 else { return "Not available" }
        if value > 0 && value < 1 { return "<1 byte/s" }
        guard value < Double(Int64.max) else { return "\(value.formatted()) bytes/s" }
        return "\(ByteCountFormatter.string(fromByteCount: Int64(value), countStyle: .binary))/s"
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
    var combine: (Value?, Value) -> Value = { _, value in value }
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
        .task(id: request) { await state.load(fetch, combine: combine) }
        .onDisappear { state.cancel() }
    }
}
