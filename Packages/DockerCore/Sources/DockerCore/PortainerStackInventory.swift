import Foundation

/// A read-only summary of a stack managed by Portainer.
public struct PortainerStackSummary: Equatable, Sendable, Identifiable {
    public let id: Int
    public let name: String
    public let status: Status
    public let isGitBacked: Bool

    public enum Status: Equatable, Sendable {
        case running
        case stopped
    }
}

public enum PortainerStackInventoryError: Error, Equatable, Sendable {
    case invalidEnvironmentID
    case invalidResponse
}

extension PortainerStackSummary {
    static func decode(from data: Data, endpointID: Int) throws -> [Self] {
        let stacks: [Stack]
        do {
            stacks = try JSONDecoder().decode([Stack].self, from: data)
        } catch {
            throw PortainerStackInventoryError.invalidResponse
        }
        var ids = Set<Int>()
        return try stacks.map { stack in
            guard stack.id > 0, stack.endpointID == endpointID,
                  !stack.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  ids.insert(stack.id).inserted else {
                throw PortainerStackInventoryError.invalidResponse
            }
            return Self(id: stack.id, name: stack.name,
                        status: stack.status == 1 ? .running : .stopped,
                        isGitBacked: stack.isGitBacked)
        }
    }
}

private struct Stack: Decodable {
    let id: Int
    let endpointID: Int
    let name: String
    let status: Int
    let isGitBacked: Bool

    enum CodingKeys: String, CodingKey {
        case id = "Id", endpointID = "EndpointId", name = "Name", status = "Status", gitConfig = "GitConfig"
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(Int.self, forKey: .id)
        endpointID = try values.decode(Int.self, forKey: .endpointID)
        name = try values.decode(String.self, forKey: .name)
        status = try values.decode(Int.self, forKey: .status)
        isGitBacked = try values.contains(.gitConfig) && !values.decodeNil(forKey: .gitConfig)
    }
}
