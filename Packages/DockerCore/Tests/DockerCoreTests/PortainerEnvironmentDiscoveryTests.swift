import DockerCore
import Foundation
import Testing

@Test func discoversSupportedPortainerEnvironments() throws {
    let data = Data(#"""
    [
      {"Id": 10, "Name": "Local", "Type": 1, "Status": 1},
      {"Id": 20, "Name": "Agent", "Type": 2, "Status": 2},
      {"Id": 30, "Name": "Unknown", "Type": 3, "Status": 1},
      {"Id": 40, "Name": "Edge", "Type": 4, "Status": 1},
      {"Id": 50, "Name": "Async", "Type": 7, "Status": 1},
      {"Id": 60, "Name": "Other status", "Type": 1, "Status": 0}
    ]
    """#.utf8)
    let result = try PortainerEnvironmentDiscovery.decode(from: data)
    #expect(result.environments.map(\.id) == ["10", "20", "60"])
    #expect(result.environments.map(\.name) == ["Local", "Agent", "Other status"])
    #expect(result.environments.map(\.status) == ["online", "offline", "offline"])
    #expect(result.environments.map(\.isOnline) == [true, false, false])
    #expect(result.skippedUnsupportedCount == 2)
    #expect(result.skippedNote == "2 Portainer Edge environments skipped (live Docker proxy & streaming logs require Standard or Agent endpoints).")
}

@Test func emptyAndSingleEdgeDiscovery() throws {
    let empty = try PortainerEnvironmentDiscovery.decode(from: Data("[]".utf8))
    #expect(empty.environments.isEmpty)
    #expect(empty.skippedUnsupportedCount == 0)
    #expect(empty.skippedNote == nil)

    let edge = try PortainerEnvironmentDiscovery.decode(from: Data(#"[{"Id":1,"Name":"Edge","Type":7,"Status":1}]"#.utf8))
    #expect(edge.environments.isEmpty)
    #expect(edge.skippedUnsupportedCount == 1)
    #expect(edge.skippedNote == "1 Portainer Edge environment skipped (live Docker proxy & streaming logs require Standard or Agent endpoints).")
}

@Test(arguments: ["{}", "[{}]", #"[{"Id":"1","Name":"bad","Type":1,"Status":1}]"#, "not json"])
func malformedPortainerDiscoveryFails(_ fixture: String) {
    #expect(throws: (any Error).self) {
        try PortainerEnvironmentDiscovery.decode(from: Data(fixture.utf8))
    }
}
