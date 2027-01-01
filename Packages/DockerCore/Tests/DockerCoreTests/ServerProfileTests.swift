@testable import DockerCore
import Foundation
import Testing

@Test func readsProfileSavedBeforeCertificateReview() throws {
    let json = #"""
    {
      "id":"F1B76155-A12D-472F-98DC-056317C0DA13","name":"Home",
      "credentialRevision":"22222222-2222-2222-2222-222222222222",
      "backendType":"portainer","baseURL":"https://example.com","authMethod":"apiKey",
      "allowInsecureTLS":true,"customHeaderNames":["X-Example"],"isDemo":false,
      "tugtainer":{"baseURL":"https://updates.example.com","hostId":1,"hostName":"Home","allowInsecureTLS":true}
    }
    """#
    let profile = try JSONDecoder().decode(ServerProfile.self, from: Data(json.utf8))
    #expect(profile.credentialRevision?.uuidString == "22222222-2222-2222-2222-222222222222")
    #expect(profile.customHeaderNames == ["X-Example"])
    #expect(profile.tugtainer?.hostId == 1)
    #expect(profile.acceptedCertificate == nil)
    #expect(profile.tugtainer?.acceptedCertificate == nil)
    let encoded = try JSONEncoder().encode(profile)
    #expect(try JSONDecoder().decode(ServerProfile.self, from: encoded) == profile)
}

@Test func profilesRespectAuthenticationOverrides() {
    let address = "https://example.com"
    let profile = ServerProfile(name: "Home", backendType: .dockge, baseURL: address)
    #expect(profile.authMethod == .usernamePassword)
    let custom = ServerProfile(name: "Home", backendType: .dockge, baseURL: address, authMethod: .customHeaders)
    #expect(custom.authMethod == .customHeaders)
}

@Test func linkedUpdatesStayWithinTheirEnvironment() {
    let link = TugtainerLink(baseURL: "https://updates.example.com", hostId: 1, hostName: "Home", environmentId: "2")
    #expect(link.covers(environment: "2", backend: .portainer))
    #expect(!link.covers(environment: "3", backend: .portainer))
    #expect(link.covers(environment: "default", backend: .directDocker))
    #expect(!link.covers(environment: "2", backend: .directDocker))
}

@Test(arguments: ["http://example.com", "https://example.com:8443", "https://other.example.com", "invalid"])
func dropsStalePinsIndependently(_ changedAddress: String) throws {
    let pin = try #require(ServerCertificate(host: "example.com", port: 443, sha256: String(repeating: "a", count: 64)))
    let link = TugtainerLink(
        baseURL: "https://example.com:443/updates", hostId: 1, hostName: "Home",
        allowInsecureTLS: true, acceptedCertificate: pin
    )
    var profile = ServerProfile(
        name: "Home", backendType: .portainer, baseURL: "https://EXAMPLE.com",
        allowInsecureTLS: true, acceptedCertificate: pin, tugtainer: link
    )
    profile.dropUnusableCertificates()
    #expect(profile.acceptedCertificate == pin)
    profile.baseURL = changedAddress
    profile.dropUnusableCertificates()
    #expect(profile.acceptedCertificate == nil)
    #expect(profile.tugtainer?.acceptedCertificate == pin)

    profile.baseURL = "https://example.com"
    profile.tugtainer?.allowInsecureTLS = false
    profile.dropUnusableCertificates()
    #expect(profile.acceptedCertificate == nil)
    #expect(profile.tugtainer?.acceptedCertificate == nil)
}
