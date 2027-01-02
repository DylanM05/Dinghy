import DockerCore
import Foundation
import Testing

private actor DashboardFixture {
    var endpoints = #"[{"Id":1,"Name":"One","Type":1,"Status":1},{"Id":2,"Name":"Two","Type":2,"Status":1}]"#
    var inventories: [String: String] = [:]
    var failingIDs: Set<String> = []
    var requests: [String] = []
    var delayed: CheckedContinuation<Data, Error>?
    var delayID: String?

    func setEndpoints(_ value: String) { endpoints = value }
    func setInventory(_ value: String, for id: String) { inventories[id] = value }
    func setFailure(_ ids: Set<String>) { failingIDs = ids }
    func setDelay(_ id: String) { delayID = id }
    func paths() -> [String] { requests }
    func waitForRequest() async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while delayed == nil {
            guard ContinuousClock.now < deadline else {
                delayID = nil
                throw URLError(.timedOut)
            }
            await Task.yield()
        }
    }
    func release() { delayed?.resume(returning: Data(#"[{"Id":"old","Names":["/old"]}]"#.utf8)); delayed = nil }
    func get(_ url: URL) async throws -> Data {
        requests.append(url.path)
        if url.path == "/api/endpoints" { return Data(endpoints.utf8) }
        let id = url.path.components(separatedBy: "/")[3]
        if failingIDs.contains(id) { throw URLError(.timedOut) }
        if delayID == id {
            delayID = nil
            return try await withCheckedThrowingContinuation { delayed = $0 }
        }
        if let inventory = inventories[id] { return Data(inventory.utf8) }
        return Data("[{\"Id\":\"\(id)\",\"Names\":[\"/container-\(id)\"]}]".utf8)
    }
}

@MainActor private func dashboard(_ fixture: DashboardFixture) -> PortainerDashboardState {
    PortainerDashboardState(client: PortainerInventoryClient(address: ServerAddress("https://example.com")!) { url in
        try await fixture.get(url)
    })
}

@Test @MainActor func dashboardSelectionSurvivesFailuresAndRediscovery() async {
    let fixture = DashboardFixture()
    await fixture.setFailure(["1"])
    let state = dashboard(fixture)
    await state.load()
    #expect(state.discovery?.environments.count == 2)
    #expect(state.selectedEnvironment?.id == "1")
    #expect(state.errorMessage != nil)
    #expect(state.containers == nil)

    state.selectEnvironment(id: "2")
    await state.load(discover: false)
    #expect(state.containers?.first?.name == "container-2")
    let timestamp = state.lastSuccess
    await fixture.setFailure(["2"])
    await state.load()
    #expect(state.selectedEnvironment?.id == "2")
    #expect(state.containers?.first?.name == "container-2")
    #expect(state.lastSuccess == timestamp)
    #expect(state.errorMessage != nil)
    await fixture.setFailure([])
    await fixture.setEndpoints(#"[{"Id":2,"Name":"Renamed","Type":2,"Status":1},{"Id":1,"Name":"One","Type":1,"Status":1}]"#)
    await state.load()
    #expect(state.selectedEnvironment?.name == "Renamed")
    await fixture.setEndpoints(#"[{"Id":1,"Name":"One","Type":1,"Status":1}]"#)
    await state.load()
    #expect(state.selectedEnvironment?.id == "1")
    #expect(state.containers?.first?.name == "container-1")
    let paths = await fixture.paths()
    #expect(paths.filter { $0 == "/api/endpoints" }.count == 4)
}

@Test @MainActor func switchingInvalidatesOldInventoryAndCompletion() async throws {
    let fixture = DashboardFixture()
    let state = dashboard(fixture)
    await state.load()
    await fixture.setDelay("1")
    let old = Task { await state.load(discover: false) }
    try await fixture.waitForRequest()
    state.selectEnvironment(id: "2")
    #expect(state.containers == nil)
    #expect(state.lastSuccess == nil)
    await state.load(discover: false)
    await fixture.release()
    await old.value
    #expect(state.selectedEnvironment?.id == "2")
    #expect(state.containers?.first?.name == "container-2")
    #expect(!state.loading)
}

@Test @MainActor func cancelledLoadDoesNotReportErrorOrReplaceData() async throws {
    let fixture = DashboardFixture()
    let state = dashboard(fixture)
    await state.load()
    let timestamp = state.lastSuccess
    await fixture.setDelay("1")
    let task = Task { await state.load(discover: false) }
    try await fixture.waitForRequest()
    task.cancel()
    await fixture.release()
    await task.value
    #expect(state.errorMessage == nil)
    #expect(state.lastSuccess == timestamp)
    #expect(state.containers?.first?.name == "container-1")
    #expect(!state.loading)
}

@Test @MainActor func groupingTracksRefreshFailureAndSelection() async {
    let fixture = DashboardFixture()
    await fixture.setInventory("""
        [
          {"Id":"a","Names":["/app"],"State":"running","Labels":{"com.docker.compose.project":"web"}},
          {"Id":"b","Names":["/db"],"State":"exited","Labels":{"com.docker.compose.project":"web"}},
          {"Id":"c","Names":["/solo"]}
        ]
        """, for: "1")
    let state = dashboard(fixture)
    await state.load()
    #expect(state.inventory?.projects.first?.status == .partial)
    #expect(state.inventory?.standalone.map(\.name) == ["solo"])

    await fixture.setInventory(#"[{"Id":"a","Names":["/app"],"State":"running","Labels":{"com.docker.compose.project":"new"}}]"#, for: "1")
    await state.load(discover: false)
    #expect(state.inventory?.projects.map(\.name) == ["new"])
    #expect(state.inventory?.projects.first?.status == .running)
    #expect(state.inventory?.standalone.isEmpty == true)
    await fixture.setFailure(["1"])
    await state.load(discover: false)
    #expect(state.inventory?.projects.map(\.name) == ["new"])

    state.selectEnvironment(id: "2")
    #expect(state.inventory == nil)
    await state.load(discover: false)
    #expect(state.inventory?.projects.isEmpty == true)
    #expect(state.inventory?.standalone.map(\.name) == ["container-2"])
}

@Test @MainActor func dashboardPreservesDecodedOrderAndGroupingParity() async throws {
    let fixture = DashboardFixture()
    let json = #"""
    [
      {"Id":"z","Names":["/z"],"State":"running","Labels":{"com.docker.compose.project":"SITE","com.docker.compose.project.config_files":"/z/later.yml","com.docker.compose.project.working_dir":"/z"}},
      {"Id":"solo-z","Names":["/solo-z"]},
      {"Id":"first","Names":["/a"],"State":"exited","Labels":{"com.docker.compose.project":"site","com.docker.compose.project.config_files":"","com.docker.compose.project.working_dir":"/first"}},
      {"Id":"tie","Names":["/A"],"State":"running","Labels":{"com.docker.compose.project":"Site","com.docker.compose.project.config_files":"/a/first.yml,/a/override.yml","com.docker.compose.project.working_dir":"/second"}},
      {"Id":"alpha","Names":["/b"],"State":"running","Labels":{"com.docker.compose.project":"Alpha"}},
      {"Id":"solo-first","Names":["/solo-a"]},
      {"Id":"solo-tie","Names":["/solo-A"],"Labels":{"com.docker.compose.project":""}}
    ]
    """#
    await fixture.setInventory(json, for: "1")
    let state = dashboard(fixture)
    await state.load()
    let inventory = try #require(state.inventory)
    let decoded = try ContainerInventory.decode(from: Data(json.utf8))
    let baseline = DashboardInventory(containers: decoded)
    #expect(inventory.containers == decoded)
    #expect(inventory.projects == baseline.projects)
    #expect(inventory.standalone == baseline.standalone)
    #expect(inventory.projects.map(\.name) == ["Alpha", "site"])
    let site = try #require(inventory.projects.last)
    #expect(site.containers.map(\.id) == ["first", "tie", "z"])
    #expect(site.status == .partial)
    #expect(site.composeFileName == "first.yml")
    #expect(site.projectPath == "/first")
    #expect(inventory.standalone.map(\.id) == ["solo-first", "solo-tie", "solo-z"])
}
