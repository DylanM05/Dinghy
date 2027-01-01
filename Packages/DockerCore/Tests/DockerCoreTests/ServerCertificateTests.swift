import DockerCore
import Foundation
import Testing

@Test func certificateLegacyPinAndEndpoint() throws {
    let fingerprint = String(repeating: "AB", count: 32)
    let data = Data("{\"host\":\"EXAMPLE.COM\",\"port\":443,\"sha256\":\"\(fingerprint)\"}".utf8)
    let certificate = try JSONDecoder().decode(ServerCertificate.self, from: data)
    #expect(certificate.sha256 == fingerprint.lowercased())
    #expect(certificate.displayFingerprint == Array(repeating: "AB", count: 32).joined(separator: ":"))
    #expect(certificate.matches(tlsHost: "example.com", port: 443))
    #expect(!certificate.matches(tlsHost: "other.example.com", port: 443))
    #expect(!certificate.matches(tlsHost: "example.com", port: 444))
    #expect(try JSONDecoder().decode(ServerCertificate.self, from: JSONEncoder().encode(certificate)) == certificate)
}

@Test func rejectsInvalidCertificatePin() {
    #expect(ServerCertificate(host: "example.com", port: 443, sha256: "bad") == nil)
    #expect(ServerCertificate(host: "example.com", port: 0, sha256: String(repeating: "a", count: 64)) == nil)
}

@Test func ipv6PinMatchesUnbracketedChallengeHost() throws {
    let pin = try #require(ServerCertificate(host: "[2001:db8::1]", port: 9443, sha256: String(repeating: "f", count: 64)))
    #expect(pin.matches(tlsHost: "2001:DB8::1", port: 9443))
    #expect(!pin.matches(tlsHost: "[2001:db8::1]", port: 443))
}

@Test func malformedStoredPinsFailDecoding() throws {
    let digest = String(repeating: "a", count: 64)
    for (host, port, hash) in [("", 443, digest), ("[host]", 443, digest), ("host", 65536, digest),
                               ("host", 443, String(repeating: "z", count: 64))] {
        let data = try JSONSerialization.data(withJSONObject: ["host": host, "port": port, "sha256": hash])
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(ServerCertificate.self, from: data)
        }
    }
}

@Test(arguments: ["example.com:443", "[garbage:garbage]", "example\0.test", "::1%", "host%00"])
func rejectsMalformedCertificateHosts(_ host: String) throws {
    let hash = String(repeating: "a", count: 64)
    #expect(ServerCertificate(host: host, port: 443, sha256: hash) == nil)
    let data = try JSONSerialization.data(withJSONObject: ["host": host, "port": 443, "sha256": hash])
    #expect(throws: DecodingError.self) {
        try JSONDecoder().decode(ServerCertificate.self, from: data)
    }
}
