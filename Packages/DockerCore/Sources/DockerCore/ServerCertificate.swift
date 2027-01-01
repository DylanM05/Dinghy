import CryptoKit
import Darwin
import Foundation
import Security

/// A saved leaf fingerprint bound to one TLS endpoint. This value does not evaluate trust.
public struct ServerCertificate: Codable, Hashable, Sendable {
    public let host: String
    public let port: Int
    public let sha256: String

    public init?(host: String, port: Int, sha256: String) {
        guard let normalizedHost = Self.normalized(host), (1...65535).contains(port),
              sha256.utf8.count == 64,
              sha256.allSatisfy({ $0.isASCII && $0.isHexDigit }) else { return nil }
        self.host = normalizedHost
        self.port = port
        self.sha256 = sha256.lowercased()
    }

    init?(trust: SecTrust, host: String, port: Int) {
        guard let chain = SecTrustCopyCertificateChain(trust) as? [SecCertificate],
              let leaf = chain.first else { return nil }
        let digest = SHA256.hash(data: SecCertificateCopyData(leaf) as Data)
        self.init(host: host, port: port, sha256: digest.map { String(format: "%02x", $0) }.joined())
    }

    private enum CodingKeys: String, CodingKey { case host, port, sha256 }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let host = try values.decode(String.self, forKey: .host)
        let port = try values.decode(Int.self, forKey: .port)
        let sha256 = try values.decode(String.self, forKey: .sha256)
        guard let certificate = Self(host: host, port: port, sha256: sha256) else {
            throw DecodingError.dataCorrupted(.init(
                codingPath: decoder.codingPath,
                debugDescription: "Invalid certificate endpoint or SHA-256 fingerprint"
            ))
        }
        self = certificate
    }

    public var displayFingerprint: String {
        var result = ""
        for (index, digit) in sha256.uppercased().enumerated() {
            if index > 0 && index.isMultiple(of: 2) { result.append(":") }
            result.append(digit)
        }
        return result
    }

    /// Compare with the TLS challenge endpoint, including its effective port.
    public func matches(tlsHost: String, port: Int) -> Bool {
        Self.normalized(tlsHost) == host && self.port == port
    }

    private static func normalized(_ host: String) -> String? {
        guard !host.isEmpty, host.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
        if !host.contains(":") {
            guard !host.contains(where: { $0.isWhitespace || "[]/?#@%\\".contains($0) }) else { return nil }
            return host.lowercased()
        }

        guard host.utf8.allSatisfy({ $0 < 128 }) else { return nil }
        let literal = host.hasPrefix("[") && host.hasSuffix("]") ? host.dropFirst().dropLast() : host[...]
        let parts = literal.split(separator: "%", maxSplits: 1, omittingEmptySubsequences: false)
        var address = in6_addr()
        guard inet_pton(AF_INET6, String(parts[0]), &address) == 1 else { return nil }
        if parts.count == 2 && !validZone(parts[1]) { return nil }
        return literal.lowercased()
    }

    private static func validZone(_ zone: Substring) -> Bool {
        !zone.isEmpty && zone.allSatisfy {
            $0.isASCII && ($0.isLetter || $0.isNumber || "-._~".contains($0))
        }
    }
}
