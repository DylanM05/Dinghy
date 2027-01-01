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
    #expect(backend.rawValue == rawValue)
    #expect(backend.id == rawValue)
    #expect(backend.defaultAuthMethod == authentication)
    #expect(try JSONEncoder().encode(backend) == JSONEncoder().encode(rawValue))
    #expect(try JSONDecoder().decode(ServerBackendType.self, from: JSONEncoder().encode(rawValue)) == backend)
}

@Test(arguments: [
    (AuthMethod.none, "none"),
    (.apiKey, "apiKey"),
    (.usernamePassword, "usernamePassword"),
    (.komodoKeySecret, "komodoKeySecret"),
    (.customHeaders, "customHeaders")
]) func authenticationPersistence(_ method: AuthMethod, _ rawValue: String) throws {
    #expect(method.rawValue == rawValue)
    #expect(method.id == rawValue)
    #expect(try JSONEncoder().encode(method) == JSONEncoder().encode(rawValue))
    #expect(try JSONDecoder().decode(AuthMethod.self, from: JSONEncoder().encode(rawValue)) == method)
}

@Test func configurableBackendsExcludeDemo() {
    #expect(ServerBackendType.configurableCases == [.portainer, .dockge, .dockhand, .komodo, .directDocker])
    #expect(Set(ServerBackendType.allCases).subtracting(ServerBackendType.configurableCases) == [.demo])
}
