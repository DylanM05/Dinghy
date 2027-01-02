@testable import DockerCore
import Foundation
import Testing

private func inspectionEnvironment() throws -> PortainerEnvironment {
    try #require(PortainerEnvironmentDiscovery.decode(from: Data(#"[{"Id":42,"Name":"Local","Type":1,"Status":1}]"#.utf8)).environments.first)
}

@Test func inspectionReadsOnlySupportedFields() async throws {
    let fixture = #"""
    {"Id":"abc123","Config":{"Tty":true,"Env":["SECRET=value"],"Labels":{"secret":"value"},"Cmd":["secret"]},
     "HostConfig":{"RestartPolicy":{"Name":"always"},"Memory":1024},
     "NetworkSettings":{"Networks":{"z":{},"a":{}}},"Mounts":[{"Destination":"/z"},{"Destination":"/a"},{}],
     "State":{"ExitCode":137,"OOMKilled":true,"Error":"secret","Health":{"Log":[{"Output":"secret"}]}}}
    """#
    let client = PortainerInventoryClient(address: ServerAddress("https://example.com/proxy/")!) { url in
        #expect(url.absoluteString == "https://example.com/proxy/api/endpoints/42/docker/containers/abc123/json")
        return Data(fixture.utf8)
    }
    let result = try await client.inspectContainer(in: inspectionEnvironment(), containerID: "abc123")
    #expect(result.restartPolicy == "always" && result.isTTY)
    #expect(result.networkNames == ["a", "z"] && result.mountDestinations == ["/a", "/z"])
    #expect(result.memoryLimitBytes == 1024 && result.exitCode == 137 && result.oomKilled == true)
    #expect(!String(reflecting: result).contains("secret"))
}

@Test func inspectionDefaultsAndIdentity() async throws {
    let environment = try inspectionEnvironment()
    let client = PortainerInventoryClient(address: ServerAddress("https://example.com")!) { _ in
        Data(#"{"Id":"abc","HostConfig":{"Memory":0}}"#.utf8)
    }
    let result = try await client.inspectContainer(in: environment, containerID: "abc")
    #expect(result.restartPolicy == "no" && !result.isTTY)
    #expect(result.networkNames.isEmpty && result.mountDestinations.isEmpty)
    #expect(result.memoryLimitBytes == nil && result.exitCode == nil && result.oomKilled == nil)
    await #expect(throws: ContainerInspectionError.containerIDMismatch) {
        try await client.inspectContainer(in: environment, containerID: "ab")
    }
    for body in ["{}", "{", #"{"Id":"abc","Config":{"Tty":"bad"}}"#] {
        let malformed = PortainerInventoryClient(address: ServerAddress("https://example.com")!) { _ in Data(body.utf8) }
        await #expect(throws: ContainerInspectionError.malformedResponse) {
            try await malformed.inspectContainer(in: environment, containerID: "abc")
        }
    }
}

@Test func inspectionValidatesAndSanitizesFailures() async throws {
    let environment = try inspectionEnvironment()
    let client = PortainerInventoryClient(address: ServerAddress("https://example.com")!) { _ in
        throw URLError(.notConnectedToInternet)
    }
    for id in ["", "../abc", "ABC", String(repeating: "a", count: 65)] {
        await #expect(throws: ContainerInspectionError.invalidContainerID) {
            try await client.inspectContainer(in: environment, containerID: id)
        }
    }
    await #expect(throws: ContainerInspectionError.unavailable) {
        try await client.inspectContainer(in: environment, containerID: "abc")
    }
    let cancelled = PortainerInventoryClient(address: ServerAddress("https://example.com")!) { _ in
        withUnsafeCurrentTask { $0?.cancel() }
        return Data(#"{"Id":"abc"}"#.utf8)
    }
    let task = Task { try await cancelled.inspectContainer(in: environment, containerID: "abc") }
    await #expect(throws: CancellationError.self) { try await task.value }
}

@Test func exitInformationUsesTheInspectedState() async throws {
    let environment = try inspectionEnvironment()
    for status in ["running", "paused", "restarting", "created", "removing", "unknown", "exited", "dead"] {
        let client = PortainerInventoryClient(address: ServerAddress("https://example.com")!) { _ in
            Data(#"{"Id":"abc","State":{"Status":"\#(status)","ExitCode":137,"OOMKilled":true}}"#.utf8)
        }
        let result = try await client.inspectContainer(in: environment, containerID: "abc")
        if status == "exited" || status == "dead" {
            #expect(result.exitInformation?.code == 137 && result.exitInformation?.oomKilled == true)
        } else {
            #expect(result.exitInformation == nil)
        }
    }
}
