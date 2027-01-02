import Foundation

public enum ComposeProjectStatus: String, Codable, Hashable, Sendable {
    case running, partial, stopped
}

public struct ComposeProject: Identifiable, Hashable, Sendable {
    public var id: String { name.lowercased() }
    public let name: String
    public let status: ComposeProjectStatus
    public let containers: [ContainerSummary]
    public let composeFileName: String?
    public let projectPath: String?
}

public enum ComposeInventory {
    public static func group(containers: [ContainerSummary]) -> (projects: [ComposeProject], standalone: [ContainerSummary]) {
        group(containers: containers, namesAlreadySorted: false)
    }

    static func group(containers: [ContainerSummary], namesAlreadySorted: Bool) -> (projects: [ComposeProject], standalone: [ContainerSummary]) {
        var indices: [String: Int] = [:]
        var groups: [(name: String, members: [ContainerSummary])] = []
        var standalone: [ContainerSummary] = []
        for container in containers {
            guard let name = container.stackName, !name.isEmpty else {
                standalone.append(container)
                continue
            }
            let key = name.lowercased()
            if let index = indices[key] {
                groups[index].members.append(container)
            } else {
                indices[key] = groups.count
                groups.append((name, [container]))
            }
        }

        let projects = groups.map { (name, containers) -> ComposeProject in
            let members = namesAlreadySorted ? containers : sorted(containers)
            let running = members.lazy.filter { $0.state == .running }.count
            let status: ComposeProjectStatus
            switch running {
            case 0: status = .stopped
            case members.count: status = .running
            default: status = .partial
            }

            func label(_ suffix: String) -> String? {
                members.lazy.compactMap { $0.labels["com.docker.compose.project." + suffix] }.first { !$0.isEmpty }
            }
            let firstFile = label("config_files")?.split(separator: ",").first
            return ComposeProject(name: name, status: status, containers: members,
                                  composeFileName: firstFile.map { URL(fileURLWithPath: String($0)).lastPathComponent },
                                  projectPath: label("working_dir"))
        }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return (projects, namesAlreadySorted ? standalone : sorted(standalone))
    }

    private static func sorted(_ containers: [ContainerSummary]) -> [ContainerSummary] {
        containers.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}
