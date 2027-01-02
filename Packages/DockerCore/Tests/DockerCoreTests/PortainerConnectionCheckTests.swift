import DockerCore
import Foundation
import Testing

@Test func portainerConnectionCheckCountsEnvironmentsAndSkippedEdge() async throws {
    let fixtures: [(String, String)] = [
        ("[]", "Connected to Portainer (0 environments)"),
        (#"[{"Id":1,"Name":"offline","Type":1,"Status":2}]"#,
         "Connected to Portainer (1 environment)"),
        ("""
         [
            {"Id":1,"Name":"online","Type":1,"Status":1},
            {"Id":2,"Name":"offline","Type":2,"Status":2},
            {"Id":3,"Name":"edge","Type":4,"Status":1},
            {"Id":4,"Name":"edge async","Type":7,"Status":2},
            {"Id":5,"Name":"other","Type":3,"Status":1}
         ]
         """,
         "Connected to Portainer (2 environments, 2 Edge skipped)"),
        (#"[{"Id":1,"Name":"edge","Type":4,"Status":1}]"#,
         "Connected to Portainer (0 environments, 1 Edge skipped)")
    ]
    for (fixture, expected) in fixtures {
        let calls = RequestRecorder()
        let client = PortainerInventoryClient(address: ServerAddress("https://example.com/proxy")!) { url in
            await calls.record(url)
            return Data(fixture.utf8)
        }
        #expect(try await client.testConnection() == expected)
        #expect(await calls.urls == [URL(string: "https://example.com/proxy/api/endpoints")!])
    }
}

@Test func portainerConnectionCheckPropagatesErrorsAndCancellation() async throws {
    let address = ServerAddress("https://example.com")!
    let invalid = PortainerInventoryClient(address: address) { _ in Data("invalid".utf8) }
    await #expect(throws: DecodingError.self) { try await invalid.testConnection() }

    let offline = PortainerInventoryClient(address: address) { _ in throw URLError(.notConnectedToInternet) }
    await #expect(throws: URLError(.notConnectedToInternet)) { try await offline.testConnection() }

    let cancelled = PortainerInventoryClient(address: address) { _ in
        withUnsafeCurrentTask { $0?.cancel() }
        return Data("[]".utf8)
    }
    let task = Task { try await cancelled.testConnection() }
    await #expect(throws: CancellationError.self) { try await task.value }
}

private actor RequestRecorder {
    private(set) var urls: [URL] = []
    func record(_ url: URL) { urls.append(url) }
}
