import Foundation

public enum ComposeProjectStatus: String, Codable, Hashable, Sendable {
    case running, partial, stopped
}

public struct ComposeProject: Identifiable, Hashable, Sendable {
    public var id: String { name }
    public let name: String
    public let status: ComposeProjectStatus
    public let containers: [ContainerSummary]
    public let composeFileName: String?
    public let projectPath: String?
}

public enum ComposeInventory {
    public static func group(containers: [ContainerSummary]) -> (projects: [ComposeProject], standalone: [ContainerSummary]) {
        var names: [String] = []
        var groups: [String: [ContainerSummary]] = [:]
        var standalone: [ContainerSummary] = []
        for container in containers {
            guard let name = container.stackName, !name.isEmpty else {
                standalone.append(container)
                continue
            }
            let key = name.lowercased()
            if groups[key] == nil { names.append(name) }
            groups[key, default: []].append(container)
        }

        let projects = names.map { name in
            let members = sorted(groups[name.lowercased()]!)
            let running = members.filter { $0.state == .running }.count
            let status: ComposeProjectStatus = running == members.count ? .running : (running == 0 ? .stopped : .partial)
            func label(_ suffix: String) -> String? {
                members.lazy.compactMap { $0.labels["com.docker.compose.project." + suffix] }.first { !$0.isEmpty }
            }
            let firstFile = label("config_files")?.split(separator: ",").first
            return ComposeProject(name: name, status: status, containers: members,
                                  composeFileName: firstFile.map { URL(fileURLWithPath: String($0)).lastPathComponent },
                                  projectPath: label("working_dir"))
        }.enumerated().sorted {
            let order = $0.element.name.localizedCaseInsensitiveCompare($1.element.name)
            return order == .orderedSame ? $0.offset < $1.offset : order == .orderedAscending
        }.map(\.element)
        return (projects, sorted(standalone))
    }

    private static func sorted(_ containers: [ContainerSummary]) -> [ContainerSummary] {
        containers.enumerated().sorted {
            let order = $0.element.name.localizedCaseInsensitiveCompare($1.element.name)
            return order == .orderedSame ? $0.offset < $1.offset : order == .orderedAscending
        }.map(\.element)
    }
}
