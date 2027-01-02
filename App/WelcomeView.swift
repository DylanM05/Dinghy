import DockerCore
import SwiftUI

struct WelcomeView: View {
    let buildInfo: BuildInfo?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    Image("DinghyMark")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 96, height: 96)
                        .accessibilityHidden(true)

                    Text("Dinghy")
                        .font(.largeTitle.bold())
                        .accessibilityAddTraits(.isHeader)

                    Text("Early development")
                        .foregroundStyle(.secondary)

                    NavigationLink("Connect to Portainer") {
                        PortainerConnectionView()
                    }
                    .buttonStyle(.borderedProminent)

                    NavigationLink("Explore demo") {
                        DemoDashboardView()
                    }
                    .buttonStyle(.bordered)

                    if let buildInfo {
                        Text("Version \(buildInfo.version) (\(buildInfo.build))")
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
                .multilineTextAlignment(.center)
                .padding()
                .frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(.center)
        }
    }
}

private struct DemoDashboardView: View {
    @State private var query = ""

    private static let containers: [ContainerSummary] = [
        .init(
            id: "demo-jellyfin", name: "jellyfin", image: "jellyfin/jellyfin:10.10.3",
            state: .running, health: .healthy, stackName: "media-stack", serviceName: "jellyfin",
            ports: [.init(hostPort: 8096, containerPort: 8096)],
            createdAt: Date(timeIntervalSince1970: 1_700_000_000)
        ),
        .init(id: "demo-bazarr", name: "bazarr", image: "lscr.io/linuxserver/bazarr:latest", state: .exited, statusText: "Exited (1) 5 minutes ago", stackName: "media-stack"),
        .init(id: "demo-grafana", name: "grafana", image: "grafana/grafana:11.3", state: .running, health: .healthy, stackName: "monitoring"),
        .init(id: "demo-uptime", name: "uptime-kuma", image: "louislam/uptime-kuma:1", state: .running, health: .unhealthy, stackName: "monitoring"),
        .init(id: "demo-zigbee", name: "zigbee2mqtt", image: "koenkk/zigbee2mqtt:latest", state: .restarting, health: .unhealthy, stackName: "home-automation"),
        .init(id: "demo-traefik", name: "traefik", image: "traefik:v3.2", state: .running, health: .healthy)
    ]

    private static let inventory = DashboardInventory(containers: containers)

    var body: some View {
        List {
            DashboardInventoryRows(inventory: Self.inventory, query: query, source: .demo)
            Section { Text("Demo data is read-only and works offline.").font(.footnote).foregroundStyle(.secondary) }
        }
        .searchable(text: $query, prompt: "Search name, image, or stack")
        .navigationTitle("Demo dashboard")
    }
}

private struct DashboardInventoryRows: View {
    let inventory: DashboardInventory
    let query: String
    let source: ContainerActivitySource

    var body: some View {
        if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let results = ContainerInventory.search(inventory.containers, query: query)
            if results.isEmpty {
                ContentUnavailableView.search(text: query)
            } else {
                Section("Containers") {
                    ForEach(results) { container in ContainerRow(container: container, source: source) }
                }
            }
        } else {
            ForEach(inventory.projects) { project in
                Section {
                    ForEach(project.containers) { container in ContainerRow(container: container, source: source) }
                } header: {
                    HStack {
                        Text(project.name)
                        Spacer()
                        Text(project.status.rawValue.capitalized)
                    }
                }
            }
            if !inventory.standalone.isEmpty {
                Section("Standalone") {
                    ForEach(inventory.standalone) { container in ContainerRow(container: container, source: source) }
                }
            }
        }
    }
}

private struct ContainerRow: View {
    let container: ContainerSummary
    let source: ContainerActivitySource

    var body: some View {
        NavigationLink {
            ContainerDetailView(container: container, source: source)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(container.name).font(.headline)
                Text(container.image).font(.subheadline).foregroundStyle(.secondary)
                if let reason = container.faultReason {
                    Label {
                        Text("Fault: \(reason)")
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                    .font(.caption)
                }
                Text("\(container.state.displayName) · Health: \(container.health == .none ? "Not available" : container.health.rawValue.capitalized)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

private struct PortainerConnectionView: View {
    @State private var address = ""
    @State private var apiKey = ""
    @State private var client: PortainerInventoryClient?
    @State private var showingDashboard = false
    @State private var errorMessage: String?

    var body: some View {
        Form {
            Section {
                TextField("HTTPS address", text: $address)
                    .textContentType(.URL)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onChange(of: address) { _, _ in
                        apiKey = ""
                        errorMessage = nil
                        client = nil
                    }
                SecureField("API key", text: $apiKey)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            } footer: {
                Text("Your API key is kept only for this session.")
            }
            if let errorMessage {
                Text(errorMessage).foregroundStyle(.red)
            }
            Button("Connect") {
                guard let serverAddress = ServerAddress(address) else {
                    errorMessage = "Enter a valid HTTPS address."
                    return
                }
                do {
                    client = try PortainerInventoryClient(address: serverAddress, credentials: ServerCredentials(apiKey: apiKey))
                    errorMessage = nil
                    apiKey = ""
                    showingDashboard = true
                } catch {
                    errorMessage = PortainerDashboardErrorMessage.message(for: error)
                }
            }
        }
        .navigationTitle("Connect to Portainer")
        .navigationDestination(isPresented: $showingDashboard) {
            if let client {
                PortainerDashboardView(client: client)
            }
        }
        .onChange(of: showingDashboard) { _, showing in
            if !showing { client = nil }
        }
    }
}

private struct PortainerDashboardView: View {
    private let client: PortainerInventoryClient
    @State private var state: PortainerDashboardState
    @State private var requestID = 0
    @State private var completedRequestID: Int?
    @State private var discover = true
    @State private var query = ""

    private func refresh() {
        discover = true
        requestID += 1
    }

    init(client: PortainerInventoryClient) {
        self.client = client
        _state = State(initialValue: PortainerDashboardState(client: client))
    }

    var body: some View {
        List {
            if state.loading {
                ProgressView(state.containers == nil ? "Loading dashboard" : "Refreshing dashboard")
            } else if let errorMessage = state.errorMessage {
                Section {
                    Text(errorMessage)
                    if let lastSuccess = state.lastSuccess {
                        Text("Showing data from \(lastSuccess.formatted())")
                            .foregroundStyle(.secondary)
                    }
                    Button("Retry") { refresh() }
                }
            }
            if let discovery = state.discovery {
                if let environment = state.selectedEnvironment {
                    Section {
                        Picker("Environment", selection: Binding(
                            get: { state.selectedEnvironment?.id ?? environment.id },
                            set: { id in
                                guard id != state.selectedEnvironment?.id else { return }
                                state.selectEnvironment(id: id)
                                discover = false
                                requestID += 1
                            }
                        )) {
                            ForEach(discovery.environments, id: \.id) { option in
                                Text(option.name).tag(option.id)
                            }
                        }
                        LabeledContent("Status", value: environment.status.capitalized)
                    }
                    if let containers = state.containers, containers.isEmpty {
                        ContentUnavailableView("No containers", systemImage: "shippingbox", description: Text("This environment has no containers."))
                    } else if let inventory = state.inventory {
                        DashboardInventoryRows(inventory: inventory, query: query, source: .connected(client, environment))
                    }
                } else {
                    ContentUnavailableView("No supported environments", systemImage: "server.rack", description: Text("Portainer did not return a supported environment."))
                }
                if let note = discovery.skippedNote {
                    Section { Text(note).font(.footnote).foregroundStyle(.secondary) }
                }
            }
        }
        .searchable(text: $query, prompt: "Search name, image, or stack")
        .navigationTitle("Portainer")
        .toolbar {
            if !state.loading && state.discovery != nil && state.errorMessage == nil {
                Button("Refresh", systemImage: "arrow.clockwise") { refresh() }
            }
        }
        .task(id: requestID) { [requestID] in
            guard completedRequestID != requestID else { return }
            await state.load(discover: discover)
            if !Task.isCancelled { completedRequestID = requestID }
        }
    }
}

#Preview {
    WelcomeView(buildInfo: nil)
}
