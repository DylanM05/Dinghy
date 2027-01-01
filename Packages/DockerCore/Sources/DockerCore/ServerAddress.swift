import Darwin
import Foundation

/// A server base URL. A valid address alone doesn't establish transport security.
public struct ServerAddress: Equatable, Sendable {
    public let url: URL

    public init?(_ input: String) {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parts = URLComponents(string: value),
              let scheme = parts.scheme?.lowercased(), scheme == "https" || scheme == "http",
              parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil,
              let host = parts.encodedHost, Self.validHost(host),
              let url = parts.url else { return nil }

        // Allow Foundation to encode international hostnames, but never repair a proxy path.
        let path = value.dropFirst(scheme.count + 3).drop { $0 != "/" }
        guard path == parts.percentEncodedPath else { return nil }

        // Foundation can report a missing port for both an empty and an overflowing port.
        let authority = url.absoluteString.dropFirst(scheme.count + 3).prefix { $0 != "/" }
        if authority != host {
            guard authority.hasPrefix(host + ":"), let port = parts.port,
                  (1...65535).contains(port) else { return nil }
        }
        self.url = url
    }

    private static func validHost(_ host: String) -> Bool {
        if host.hasPrefix("["), host.hasSuffix("]") {
            let literal = host.dropFirst().dropLast()
            let pieces = literal.components(separatedBy: "%25")
            guard pieces.count <= 2, let ip = pieces.first, !ip.contains("%") else { return false }
            if pieces.count == 2 {
                let zone = pieces[1]
                guard !zone.isEmpty, zone.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "-._~".contains($0)) }) else { return false }
            }
            var address = in6_addr()
            return inet_pton(AF_INET6, ip, &address) == 1
        }
        if host.allSatisfy({ $0.isNumber || $0 == "." }) {
            var address = in_addr()
            return inet_pton(AF_INET, host, &address) == 1
        }

        let name = host.hasSuffix(".") ? host.dropLast() : host[...]
        guard name.utf8.count <= 253 else { return false }
        return name.split(separator: ".", omittingEmptySubsequences: false).allSatisfy { label in
            (1...63).contains(label.utf8.count) && label.first != "-" && label.last != "-" &&
                label.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
        }
    }
}
