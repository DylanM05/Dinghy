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
                    .buttonStyle(.borderedProminent)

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
        .init(id: "demo-jellyfin", name: "jellyfin", image: "jellyfin/jellyfin:10.10.3", state: .running, health: .healthy, stackName: "media-stack"),
        .init(id: "demo-bazarr", name: "bazarr", image: "lscr.io/linuxserver/bazarr:latest", state: .exited, statusText: "Exited (1) 5 minutes ago", stackName: "media-stack"),
        .init(id: "demo-grafana", name: "grafana", image: "grafana/grafana:11.3", state: .running, health: .healthy, stackName: "monitoring"),
        .init(id: "demo-uptime", name: "uptime-kuma", image: "louislam/uptime-kuma:1", state: .running, health: .unhealthy, stackName: "monitoring"),
        .init(id: "demo-zigbee", name: "zigbee2mqtt", image: "koenkk/zigbee2mqtt:latest", state: .restarting, health: .unhealthy, stackName: "home-automation"),
        .init(id: "demo-traefik", name: "traefik", image: "traefik:v3.2", state: .running, health: .healthy)
    ]

    var body: some View {
        let results = ContainerInventory.search(Self.containers, query: query)
        List {
            if !results.isEmpty {
                Section {
                    ForEach(results) { container in
                        ContainerRow(container: container)
                    }
                } header: {
                    Text("Sample containers")
                } footer: {
                    Text("Demo data is read-only and works offline.")
                }
            }
        }
        .overlay {
            if results.isEmpty {
                ContentUnavailableView.search(text: query)
            }
        }
        .searchable(text: $query, prompt: "Search name, image, or stack")
        .navigationTitle("Demo dashboard")
    }
}

private struct ContainerRow: View {
    let container: ContainerSummary

    var body: some View {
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
                guard let serverAddress = ServerAddress(address), serverAddress.url.scheme?.lowercased() == "https" else {
                    errorMessage = "Enter a valid HTTPS address."
                    return
                }
                do {
                    client = try PortainerInventoryClient(address: serverAddress, credentials: ServerCredentials(apiKey: apiKey))
                    errorMessage = nil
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
        .onDisappear {
            if !showingDashboard {
                apiKey = ""
                client = nil
            }
        }
        .onChange(of: showingDashboard) { _, showing in
            if !showing {
                apiKey = ""
                client = nil
            }
        }
    }
}

private struct PortainerDashboardView: View {
    let client: PortainerInventoryClient
    @State private var result: PortainerDashboardRefresh?
    @State private var errorMessage: String?
    @State private var requestID = 0
    @State private var query = ""

    var body: some View {
        List {
            if let result {
                if let environment = result.selectedEnvironment {
                    Section("Environment") {
                        Text(environment.name)
                        Text(environment.status.capitalized).foregroundStyle(.secondary)
                    }
                    if result.containers.isEmpty {
                        ContentUnavailableView("No containers", systemImage: "shippingbox", description: Text("This environment has no containers."))
                    } else {
                        let results = ContainerInventory.search(result.containers, query: query)
                        if results.isEmpty {
                            ContentUnavailableView.search(text: query)
                        } else {
                            Section("Containers") {
                                ForEach(results) { container in
                                    ContainerRow(container: container)
                                }
                            }
                        }
                    }
                } else {
                    ContentUnavailableView("No supported environments", systemImage: "server.rack", description: Text("Portainer did not return a supported environment."))
                }
                if let note = result.discovery.skippedNote {
                    Section { Text(note).font(.footnote).foregroundStyle(.secondary) }
                }
            } else if let errorMessage {
                Section {
                    Text(errorMessage)
                    Button("Retry") { requestID += 1 }
                }
            } else {
                ProgressView("Loading dashboard")
            }
        }
        .searchable(text: $query, prompt: "Search name, image, or stack")
        .navigationTitle("Portainer")
        .task(id: requestID) {
            result = nil
            errorMessage = nil
            do {
                let refreshed = try await client.refreshDashboard()
                try Task.checkCancellation()
                result = refreshed
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = PortainerDashboardErrorMessage.message(for: error)
            }
        }
    }
}

#Preview {
    WelcomeView(buildInfo: nil)
}
