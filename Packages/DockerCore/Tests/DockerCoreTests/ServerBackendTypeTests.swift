import DockerCore
import Foundation
import Testing

@Test(arguments: [
    (ServerBackendType.portainer, "portainer", AuthMethod.apiKey),
    (.dockge, "dockge", .usernamePassword),
    (.dockhand, "dockhand", .apiKey),
    (.komodo, "komodo", .komodoKeySecret),
    (.directDocker, "directDocker", .none),
    (.demo, "demo", .none)
]) func backendPersistenceAndDefaultAuthentication(
    _ backend: ServerBackendType, _ rawValue: String, _ authentication: AuthMethod
) throws {
    #expect(backend.defaultAuthMethod == authentication)
    #expect(backend.id == rawValue)
    try checkStoredValue(backend, rawValue)
}

@Test(arguments: [
    (AuthMethod.none, "none"),
    (.apiKey, "apiKey"),
    (.usernamePassword, "usernamePassword"),
    (.komodoKeySecret, "komodoKeySecret"),
    (.customHeaders, "customHeaders")
]) func authenticationPersistence(_ method: AuthMethod, _ rawValue: String) throws {
    #expect(method.id == rawValue)
    try checkStoredValue(method, rawValue)
}

@Test func configurableBackendsExcludeDemo() {
    #expect(ServerBackendType.configurableCases == [.portainer, .dockge, .dockhand, .komodo, .directDocker])
    #expect(Set(ServerBackendType.allCases).subtracting(ServerBackendType.configurableCases) == [.demo])
}

private func checkStoredValue<T: Codable & Equatable>(_ value: T, _ rawValue: String) throws {
    let stored = try JSONEncoder().encode(rawValue)
    #expect(try JSONDecoder().decode(T.self, from: stored) == value)
    #expect(try JSONEncoder().encode(value) == stored)
}
