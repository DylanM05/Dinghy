@testable import DockerCore
import Foundation
import Security
import Testing

@Test func fingerprintsLeafWithoutEvaluatingTrust() throws {
    // Self-signed fixture.invalid leaf. The expected fingerprint comes from OpenSSL.
    let base64 = """
    MIIBGzCBwgIBezAKBggqhkjOPQQDAjAaMRgwFgYDVQQDDA9maXh0dXJlLmludmFsaWQw
    HhcNMjcwMTAxMTYzMTIyWhcNMjcwMTAzMTYzMTIyWjAaMRgwFgYDVQQDDA9maXh0dXJl
    LmludmFsaWQwWTATBgcqhkjOPQIBBggqhkjOPQMBBwNCAARLg3XZKIOYXHVB4trJEMc2
    4xPIPwDx+N/CVeoMr32GzETJsbpe24G30H2w67uKB8svIxTxdGKCPWczcn6q0amHMAoG
    CCqGSM49BAMCA0gAMEUCIF91FztI9KwebnXWff5yF/x2vdm+P0JpDpg0ECOMsrMTAiEA
    tm6oVyD47OSEqxBrrQckdFiTSEH7TfdAyZN2EeKwJ3A=
    """
    let data = try #require(Data(base64Encoded: base64, options: .ignoreUnknownCharacters))
    let leaf = try #require(SecCertificateCreateWithData(nil, data as CFData))
    var trust: SecTrust?
    #expect(SecTrustCreateWithCertificates(leaf, SecPolicyCreateBasicX509(), &trust) == errSecSuccess)
    let trustValue = try #require(trust)
    try #require(SecTrustSetNetworkFetchAllowed(trustValue, false) == errSecSuccess)
    let pin = try #require(ServerCertificate(trust: trustValue, host: "EXAMPLE.COM", port: 9443))
    #expect(pin.sha256 == "6b86597a3c19b2fee8525a5a5ff73f382c8976c5521e9f0a5474f4991a3cff40")
    #expect(pin.matches(tlsHost: "example.com", port: 9443))
    #expect(!pin.matches(tlsHost: "example.com", port: 443))
    #expect(ServerCertificate(trust: trustValue, host: "example.com", port: 0) == nil)
}
