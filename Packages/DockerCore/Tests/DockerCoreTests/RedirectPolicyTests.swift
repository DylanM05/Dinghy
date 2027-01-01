@testable import DockerCore
import Foundation
import Testing

@Test(arguments: [
    ("https://nas.local:9443/api", "https://nas.local:9443/api/", true),
    ("https://[::1]/a", "https://[::1]:443/b", true),
    ("https://example.com/a", "wss://EXAMPLE.com:443/b?q=1", true),
    ("ws://example.com", "http://example.com:80/path", true),
    ("https://example.com", "http://example.com:443", false),
    ("wss://example.com", "ws://example.com", false),
    ("https://user@example.com", "https://example.com", false),
    ("https://example.com", "https://example.com:99999999999999999999999", false),
    ("https://example.com", "https://other.com", false),
    ("https://example.com", "https://example.com:444", false),
    ("https://example.com", "https://user@example.com", false),
    ("https://example.com", "https://example.com:", false),
    ("https://example.com", "https://example.com:65536", false),
    ("https://example.com", "ftp://example.com", false),
    ("https://-bad.example", "https://-bad.example", false)
]) func redirectOrigins(_ source: String, _ target: String, _ allowed: Bool) {
    let result = RedirectPolicy.allows(
        original: URL(string: source), destination: URL(string: target), invalidated: false
    )
    #expect(result == allowed)
}

@Test func invalidatedOrMissingURLsAreRejected() {
    let url = URL(string: "https://example.com")
    #expect(!RedirectPolicy.allows(original: url, destination: url, invalidated: true))
    #expect(!RedirectPolicy.allows(original: nil, destination: url, invalidated: false))
    #expect(!RedirectPolicy.allows(original: url, destination: nil, invalidated: false))
}
