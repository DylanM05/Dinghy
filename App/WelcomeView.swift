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
                        VStack(alignment: .leading, spacing: 4) {
                            Text(container.name).font(.headline)
                            Text(container.image).font(.subheadline).foregroundStyle(.secondary)
                            if let reason = container.faultReason {
                                Label {
                                    Text("Fault: \(reason)")
                                } icon: {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .foregroundStyle(.orange)
                                }
                                .font(.caption)
                            }
                            Text("\(container.state.displayName) · Health: \(container.health == .none ? "Not available" : container.health.rawValue.capitalized)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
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

#Preview {
    WelcomeView(buildInfo: nil)
}
