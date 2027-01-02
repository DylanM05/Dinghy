import Foundation

public struct ContainerInspection: Sendable, Equatable {
    public let restartPolicy: String
    public let isTTY: Bool
    public let networkNames: [String]
    public let mountDestinations: [String]
    public let memoryLimitBytes: UInt64?
    public let exitCode: Int?
    public let oomKilled: Bool?

    public let state: ContainerState
    public var exitInformation: (code: Int?, oomKilled: Bool?)? {
        guard state == .exited || state == .dead, exitCode != nil || oomKilled != nil else { return nil }
        return (exitCode, oomKilled)
    }
}

public enum ContainerInspectionError: Error, Equatable, Sendable {
    case invalidContainerID
    case unavailable
    case malformedResponse
    case containerIDMismatch
}

public extension PortainerInventoryClient {
    /// Reads only the supported inspection fields for the exact container ID.
    func inspectContainer(in environment: PortainerEnvironment, containerID: String) async throws -> ContainerInspection {
        let data: Data
        do {
            data = try await containerData(in: environment, containerID: containerID, resource: "json", query: [])
        } catch is CancellationError {
            throw CancellationError()
        } catch PortainerContainerPathError.invalidContainerID {
            throw ContainerInspectionError.invalidContainerID
        } catch {
            try Task.checkCancellation()
            throw ContainerInspectionError.unavailable
        }

        let raw: RawInspection
        do {
            raw = try JSONDecoder().decode(RawInspection.self, from: data)
        } catch {
            throw ContainerInspectionError.malformedResponse
        }
        guard raw.Id == containerID else { throw ContainerInspectionError.containerIDMismatch }
        try Task.checkCancellation()
        return ContainerInspection(
            restartPolicy: raw.HostConfig?.RestartPolicy?.Name ?? "no",
            isTTY: raw.Config?.Tty ?? false,
            networkNames: (raw.NetworkSettings?.Networks?.keys.map { $0 } ?? []).sorted(),
            mountDestinations: (raw.Mounts ?? []).compactMap(\.Destination).sorted(),
            memoryLimitBytes: raw.HostConfig?.Memory.flatMap { $0 > 0 ? $0 : nil },
            exitCode: raw.State?.ExitCode,
            oomKilled: raw.State?.OOMKilled,
            state: ContainerState(dockerState: raw.State?.Status ?? "")
        )
    }
}

private struct RawInspection: Decodable {
    struct State: Decodable { let Status: String?; let ExitCode: Int?; let OOMKilled: Bool? }
    struct Config: Decodable { let Tty: Bool? }
    struct HostConfig: Decodable {
        struct RestartPolicy: Decodable { let Name: String? }
        let RestartPolicy: RestartPolicy?
        let Memory: UInt64?
    }
    struct NetworkSettings: Decodable {
        struct Network: Decodable {}
        let Networks: [String: Network]?
    }
    struct Mount: Decodable { let Destination: String? }

    let Id: String
    let State: State?
    let Config: Config?
    let HostConfig: HostConfig?
    let NetworkSettings: NetworkSettings?
    let Mounts: [Mount]?
}
