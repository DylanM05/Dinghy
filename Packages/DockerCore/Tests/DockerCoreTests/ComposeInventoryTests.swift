import DockerCore
import Foundation
import Testing

@Test func groupsDecodedComposeInventory() throws {
    let data = Data(#"""
    [
      {"Id":"1","Names":["/z-web"],"State":"running","Labels":{"com.docker.compose.project":"Site","com.docker.compose.project.config_files":"/srv/site/compose.yaml,/srv/site/override.yaml","com.docker.compose.project.working_dir":"/srv/site"}},
      {"Id":"2","Names":["/a-db"],"State":"exited","Labels":{"com.docker.compose.project":"site"}},
      {"Id":"3","Names":["/other"],"State":"running","Labels":{"com.docker.compose.project":"Alpha"}},
      {"Id":"4","Names":["/alone-z"],"State":"running"},
      {"Id":"5","Names":["/alone-a"],"Labels":{"com.docker.compose.project":""}},
      {"Id":"6","Names":["/off"],"State":"paused","Labels":{"com.docker.compose.project":"Stopped"}}
    ]
    """#.utf8)
    let decoded = try ContainerInventory.decode(from: data)
    let result = ComposeInventory.group(containers: decoded)
    #expect(result.projects.map(\.name) == ["Alpha", "site", "Stopped"])
    #expect(result.projects.map(\.status) == [.running, .partial, .stopped])
    try #require(result.projects.count == 3)
    #expect(result.projects[1].containers.map(\.id) == ["2", "1"])
    #expect(result.projects[1].composeFileName == "compose.yaml")
    #expect(result.projects[1].projectPath == "/srv/site")
    #expect(result.standalone.map(\.id) == ["5", "4"])
}

@Test func groupingKeepsFirstSpellingAndUsesFirstSortedNonemptyLabels() throws {
    let members = [
        ContainerSummary(id: "1", name: "z", image: "", state: .running, stackName: "SITE", labels: ["com.docker.compose.project.config_files": "/z/second.yml", "com.docker.compose.project.working_dir": "/z"]),
        ContainerSummary(id: "2", name: "a", image: "", state: .running, stackName: "site", labels: ["com.docker.compose.project.config_files": "/a/first.yml,/a/override.yml", "com.docker.compose.project.working_dir": ""]),
        ContainerSummary(id: "3", name: "A", image: "", state: .running, stackName: "Site")
    ]
    let result = ComposeInventory.group(containers: members)
    try #require(result.projects.count == 1)
    #expect(result.projects[0].id == "site")
    #expect(result.projects[0].name == "SITE")
    #expect(result.projects[0].containers.map(\.id) == ["2", "3", "1"])
    #expect(result.projects[0].composeFileName == "first.yml")
    #expect(result.projects[0].projectPath == "/z")
    #expect(result.projects[0].status == .running)
    #expect(ComposeInventory.group(containers: []).projects.isEmpty)
}
