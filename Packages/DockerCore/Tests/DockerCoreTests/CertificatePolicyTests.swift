@testable import DockerCore
import Testing

private func certificate(
    host: String = "example.com", port: Int = 443, digit: String = "a"
) throws -> ServerCertificate {
    try #require(ServerCertificate(host: host, port: port, sha256: String(repeating: digit, count: 64)))
}

private func decide(
    accepted: ServerCertificate? = nil,
    presented: ServerCertificate? = nil,
    invalidated: Bool = false,
    reviewEnabled: Bool = true
) -> CertificatePolicy.Decision {
    CertificatePolicy.decide(
        invalidated: invalidated, reviewEnabled: reviewEnabled,
        host: "EXAMPLE.com", port: 443, accepted: accepted, presented: presented
    )
}

@Test func invalidationTakesPrecedenceOverPinsAndSystemTrust() throws {
    let pin = try certificate()
    #expect(decide(accepted: pin, presented: pin, invalidated: true) == .cancel)
    #expect(decide(invalidated: true, reviewEnabled: false) == .cancel)
}

@Test func disabledReviewIgnoresSavedCertificate() throws {
    let pin = try certificate()
    #expect(decide(accepted: pin, presented: pin, reviewEnabled: false) == .systemDefault(presentedForReview: nil))
}

@Test func pinnedEndpointRequiresTheAcceptedLeaf() throws {
    let pin = try certificate()
    let changed = try certificate(digit: "b")
    #expect(decide(accepted: pin, presented: pin) == .useAcceptedCertificate)
    #expect(decide(accepted: pin, presented: changed) == .rejectReplacement(changed))
    #expect(decide(accepted: pin) == .cancel)
}

@Test func unpinnedEndpointUsesSystemTrust() throws {
    let leaf = try certificate()
    #expect(decide(presented: leaf) == .systemDefault(presentedForReview: leaf))
    #expect(decide() == .systemDefault(presentedForReview: nil))
}

@Test(arguments: [("other.example.com", 443), ("example.com", 9443)])
func certificatesAreScopedToTheChallengeEndpoint(host: String, port: Int) throws {
    let other = try certificate(host: host, port: port)
    let leaf = try certificate()
    #expect(decide(accepted: other, presented: leaf) == .systemDefault(presentedForReview: leaf))
    #expect(decide(accepted: other, presented: other) == .cancel)
    #expect(decide(presented: other) == .cancel)
}
