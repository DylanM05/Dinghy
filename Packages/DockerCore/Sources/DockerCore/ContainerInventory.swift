import Foundation

public enum ContainerState: String, Codable, Hashable, Sendable {
    case running
    case paused
    case restarting
    case exited
    case created
    case dead
    case removing
    case unknown

    public init(dockerState: String) {
        switch dockerState.lowercased() {
        case "running", "up": self = .running
        case "paused": self = .paused
        case "restarting": self = .restarting
        case "exited", "stopped": self = .exited
        case "created": self = .created
        case "dead": self = .dead
        case "removing": self = .removing
        default: self = .unknown
        }
    }

    public var displayName: String {
        rawValue.capitalized
    }
}

public enum ContainerHealth: String, Codable, Hashable, Sendable {
    case healthy
    case unhealthy
    case starting
    case none

    public init(statusText: String) {
        let lower = statusText.lowercased()
        if lower.contains("(unhealthy)") || lower == "unhealthy" {
            self = .unhealthy
        } else if lower.contains("(healthy)") || lower == "healthy" {
            self = .healthy
        } else if lower.contains("(health: starting)") || lower == "starting" {
            self = .starting
        } else {
            self = .none
        }
    }
}

public struct ContainerPortMapping: Codable, Hashable, Sendable {
    public var hostPort: Int?
    public var containerPort: Int
    public var protocolType: String

    public init(hostPort: Int? = nil, containerPort: Int, protocolType: String = "tcp") {
        self.hostPort = hostPort
        self.containerPort = containerPort
        self.protocolType = protocolType
    }

    public var formatted: String {
        if let hostPort {
            return "\(hostPort)→\(containerPort)/\(protocolType)"
        }
        return "\(containerPort)/\(protocolType)"
    }
}

public struct ContainerSummary: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var image: String
    public var state: ContainerState
    public var health: ContainerHealth
    public var statusText: String
    public var stackName: String?
    public var serviceName: String?
    public var ports: [ContainerPortMapping]
    public var createdAt: Date?
    public var labels: [String: String]

    public init(
        id: String,
        name: String,
        image: String,
        state: ContainerState,
        health: ContainerHealth = .none,
        statusText: String = "",
        stackName: String? = nil,
        serviceName: String? = nil,
        ports: [ContainerPortMapping] = [],
        createdAt: Date? = nil,
        labels: [String: String] = [:]
    ) {
        self.id = id
        self.name = name
        self.image = image
        self.state = state
        self.health = health
        self.statusText = statusText
        self.stackName = stackName
        self.serviceName = serviceName
        self.ports = ports
        self.createdAt = createdAt
        self.labels = labels
    }

    public var faultReason: String? {
        switch state {
        case .dead: return "Dead"
        case .restarting: return "Restarting"
        case .running where health == .unhealthy: return "Unhealthy"
        case .exited:
            guard let range = statusText.range(of: #"^Exited \((-?\d+)\)"#, options: [.regularExpression, .caseInsensitive]),
                  let code = Int(statusText[range].dropFirst("Exited (".count).dropLast()), code != 0 else { return nil }
            return "Exited with code \(code)"
        default: return nil
        }
    }

    public var isFault: Bool { faultReason != nil }

    public var isUnhealthy: Bool {
        health == .unhealthy || state == .restarting || state == .dead
    }
}

public enum ContainerInventory {
    public static func search(_ containers: [ContainerSummary], query: String) -> [ContainerSummary] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return containers }
        return containers.filter {
            $0.name.localizedCaseInsensitiveContains(query)
                || $0.image.localizedCaseInsensitiveContains(query)
                || ($0.stackName?.localizedCaseInsensitiveContains(query) ?? false)
        }
    }

    public static func decode(from data: Data) throws -> [ContainerSummary] {
        let slashes = CharacterSet(charactersIn: "/")
        return try JSONDecoder().decode([RawContainer].self, from: data).map { raw in
            let labels = raw.Labels ?? [:]
            let status = raw.Status ?? ""
            return ContainerSummary(
                id: raw.Id,
                name: (raw.Names?.first ?? raw.Id).trimmingCharacters(in: slashes),
                image: raw.Image ?? "unknown",
                state: ContainerState(dockerState: raw.State ?? "unknown"),
                health: ContainerHealth(statusText: status),
                statusText: status,
                stackName: labels["com.docker.compose.project"],
                serviceName: labels["com.docker.compose.service"],
                ports: (raw.Ports ?? []).map {
                    ContainerPortMapping(hostPort: $0.PublicPort, containerPort: $0.PrivatePort, protocolType: $0.Type ?? "tcp")
                },
                createdAt: raw.Created.map { Date(timeIntervalSince1970: TimeInterval($0)) },
                labels: labels
            )
        }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

private struct RawContainer: Decodable {
    let Id: String
    let Names: [String]?
    let Image: String?
    let State: String?
    let Status: String?
    let Created: Int64?
    let Labels: [String: String]?
    let Ports: [RawPort]?
}

private struct RawPort: Decodable {
    let PrivatePort: Int
    let PublicPort: Int?
    let `Type`: String?
}
