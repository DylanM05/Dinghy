import DockerCore
import Foundation
import Testing

@Test func certificateLegacyPinAndEndpoint() throws {
    let fingerprint = String(repeating: "AB09", count: 16)
    let data = Data("{\"host\":\"EXAMPLE.COM\",\"port\":443,\"sha256\":\"\(fingerprint)\"}".utf8)
    let certificate = try JSONDecoder().decode(ServerCertificate.self, from: data)
    #expect(certificate.sha256 == fingerprint.lowercased())
    #expect(certificate.displayFingerprint == Array(repeating: "AB:09", count: 16).joined(separator: ":"))
    #expect(certificate.matches(tlsHost: "example.com", port: 443))
    #expect(!certificate.matches(tlsHost: "other.example.com", port: 443))
    #expect(!certificate.matches(tlsHost: "example.com", port: 444))
    #expect(try JSONDecoder().decode(ServerCertificate.self, from: JSONEncoder().encode(certificate)) == certificate)
}

@Test func ipv6PinMatchesUnbracketedChallengeHost() throws {
    let pin = try #require(ServerCertificate(host: "[2001:db8::1]", port: 9443, sha256: String(repeating: "f", count: 64)))
    #expect(pin.matches(tlsHost: "2001:DB8::1", port: 9443))
    #expect(!pin.matches(tlsHost: "[2001:db8::1]", port: 443))
}

@Test(arguments: ["", "[host]", "example.com:443", "[garbage:garbage]", "example\0.test",
                  "::1%", "::1%\u{0301}", "::1%\u{FE0F}", "::1%en0%en1", "host%00"])
func rejectsMalformedCertificateHosts(_ host: String) throws {
    try checkInvalidPin(host: host)
}

@Test func rejectsMalformedPortAndFingerprint() throws {
    try checkInvalidPin(port: 0)
    try checkInvalidPin(port: 65536)
    try checkInvalidPin(hash: "bad")
    try checkInvalidPin(hash: String(repeating: "z", count: 64))
}

private func checkInvalidPin(
    host: String = "example.com", port: Int = 443, hash: String = String(repeating: "a", count: 64)
) throws {
    #expect(ServerCertificate(host: host, port: port, sha256: hash) == nil)
    let data = try JSONSerialization.data(withJSONObject: ["host": host, "port": port, "sha256": hash])
    #expect(throws: DecodingError.self) {
        try JSONDecoder().decode(ServerCertificate.self, from: data)
    }
}
