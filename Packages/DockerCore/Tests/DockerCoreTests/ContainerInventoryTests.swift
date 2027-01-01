import DockerCore
import Foundation
import Testing

@Test func emptyInventory() throws {
    let containers = try ContainerInventory.decode(from: Data("[]".utf8))
    #expect(containers.isEmpty)
}

@Test func decodesContainerInventory() throws {
    let data = Data(#"""
    [
      {"Id":"b", "Names":["/zebra", "/alias"], "Image":"nginx", "State":"UP", "Status":"Up 5 minutes (healthy)", "Created":1700000000,
       "Labels":{"com.docker.compose.project":"site", "com.docker.compose.service":"web", "other":"value"},
       "Ports":[{"PrivatePort":80,"PublicPort":8080}, {"PrivatePort":53,"Type":"udp"}]},
      {"Id":"a", "Names":["/Alpha/"], "State":"stopped", "Status":"Exited (unhealthy)"},
      {"Id":"c"}
    ]
    """#.utf8)
    let containers = try ContainerInventory.decode(from: data)
    try #require(containers.count == 3)
    #expect(containers.map(\.name) == ["Alpha", "c", "zebra"])
    let first = containers[0]
    #expect(first.state == .exited && first.health == .unhealthy && first.isUnhealthy)
    let defaults = containers[1]
    #expect(defaults.image == "unknown" && defaults.state == .unknown && defaults.health == .none)
    #expect(defaults.statusText == "" && defaults.ports.isEmpty && defaults.labels.isEmpty && defaults.createdAt == nil)
    let web = containers[2]
    #expect(web.state == .running && web.health == .healthy && !web.isUnhealthy)
    #expect(web.stackName == "site" && web.serviceName == "web" && web.labels["other"] == "value")
    #expect(web.createdAt == Date(timeIntervalSince1970: 1700000000))
    #expect(web.ports.map(\.formatted) == ["8080→80/tcp", "53/udp"])
}

@Test func containerStatesAndHealth() {
    #expect(ContainerState(dockerState: "PAUSED") == .paused)
    #expect(ContainerState(dockerState: "restarting") == .restarting)
    #expect(ContainerState(dockerState: "created") == .created)
    #expect(ContainerState(dockerState: "dead") == .dead)
    #expect(ContainerState(dockerState: "removing") == .removing)
    #expect(ContainerState(dockerState: "other") == .unknown)
    #expect(ContainerHealth(statusText: "Up (health: starting)") == .starting)
    #expect(ContainerHealth(statusText: "HEALTHY") == .healthy)
    #expect(ContainerHealth(statusText: "unhealthy") == .unhealthy)
    #expect(ContainerHealth(statusText: "Up") == .none)
}

@Test(arguments: ["{}", "[{}]", #"[{"Id":"x","Ports":[{}]}]"#, "invalid"])
func malformedInventoryFails(_ fixture: String) {
    #expect(throws: (any Error).self) {
        try ContainerInventory.decode(from: Data(fixture.utf8))
    }
}

@Test func searchesContainerNameImageAndStack() {
    let containers = [
        ContainerSummary(id: "1", name: "Jellyfin", image: "example/server:latest", state: .running, stackName: "Media-Stack"),
        ContainerSummary(id: "2", name: "grafana", image: "grafana/grafana:11", state: .running),
        ContainerSummary(id: "3", name: "bazarr", image: "linuxserver/bazarr", state: .exited, stackName: "Media-Stack")
    ]
    #expect(ContainerInventory.search(containers, query: "") == containers)
    #expect(ContainerInventory.search(containers, query: "  \n") == containers)
    #expect(ContainerInventory.search(containers, query: " JELLY\n").map(\.id) == ["1"])
    #expect(ContainerInventory.search(containers, query: "SERVER").map(\.id) == ["1", "3"])
    #expect(ContainerInventory.search(containers, query: "MEDIA").map(\.id) == ["1", "3"])
    #expect(ContainerInventory.search(containers, query: "missing").isEmpty)
}
