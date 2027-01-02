import DockerCore
import SwiftUI

struct ContainerDetailView: View {
    let container: ContainerSummary

    var body: some View {
        List {
            Section {
                LabeledContent("State", value: container.state.displayName)
                LabeledContent("Health", value: container.health == .none ? "Not available" : container.health.rawValue.capitalized)
                if let reason = container.faultReason {
                    LabeledContent("Fault", value: reason)
                }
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
