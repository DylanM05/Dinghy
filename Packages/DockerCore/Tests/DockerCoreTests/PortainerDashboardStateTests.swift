import DockerCore
import Foundation
import Testing

private actor DashboardFixture {
    var endpoints = #"[{"Id":1,"Name":"One","Type":1,"Status":1},{"Id":2,"Name":"Two","Type":2,"Status":1}]"#
    var failingIDs: Set<String> = []
    var requests: [String] = []
    var delayed: CheckedContinuation<Data, Error>?
    var delayID: String?

    func setEndpoints(_ value: String) { endpoints = value }
    func setFailure(_ ids: Set<String>) { failingIDs = ids }
    func setDelay(_ id: String) { delayID = id }
    func paths() -> [String] { requests }
    func hasDelay() -> Bool { delayed != nil }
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

@Test @MainActor func switchingInvalidatesOldInventoryAndCompletion() async {
    let fixture = DashboardFixture()
    let state = dashboard(fixture)
    await state.load()
    await fixture.setDelay("1")
    let old = Task { await state.load(discover: false) }
    while !(await fixture.hasDelay()) { await Task.yield() }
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

@Test @MainActor func cancelledLoadDoesNotReportErrorOrReplaceData() async {
    let fixture = DashboardFixture()
    let state = dashboard(fixture)
    await state.load()
    let timestamp = state.lastSuccess
    await fixture.setDelay("1")
    let task = Task { await state.load(discover: false) }
    while !(await fixture.hasDelay()) { await Task.yield() }
    task.cancel()
    await fixture.release()
    await task.value
    #expect(state.errorMessage == nil)
    #expect(state.lastSuccess == timestamp)
    #expect(state.containers?.first?.name == "container-1")
    #expect(!state.loading)
}
