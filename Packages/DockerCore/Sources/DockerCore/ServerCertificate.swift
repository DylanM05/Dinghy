import Foundation

/// A saved leaf fingerprint bound to one TLS endpoint. This value does not evaluate trust.
public struct ServerCertificate: Codable, Hashable, Sendable {
    public let host: String
    public let port: Int
    public let sha256: String

    public init?(host: String, port: Int, sha256: String) {
        let normalizedHost = Self.normalized(host)
        let fingerprint = sha256.lowercased()
        guard let normalizedHost, (1...65535).contains(port),
              fingerprint.utf8.count == 64,
              fingerprint.allSatisfy({ $0.isASCII && $0.isHexDigit }) else { return nil }
        self.host = normalizedHost
        self.port = port
        self.sha256 = fingerprint
    }

    private enum CodingKeys: String, CodingKey { case host, port, sha256 }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let host = try values.decode(String.self, forKey: .host)
        let port = try values.decode(Int.self, forKey: .port)
        let sha256 = try values.decode(String.self, forKey: .sha256)
        guard let certificate = Self(host: host, port: port, sha256: sha256) else {
            throw DecodingError.dataCorruptedError(forKey: .sha256, in: values, debugDescription: "Invalid certificate pin")
        }
        self = certificate
    }

    public var displayFingerprint: String {
        stride(from: 0, to: sha256.count, by: 2)
            .map { sha256.dropFirst($0).prefix(2).uppercased() }
            .joined(separator: ":")
    }

    /// Compare with the TLS challenge endpoint, including its effective port.
    public func matches(tlsHost: String, port: Int) -> Bool {
        Self.normalized(tlsHost) == host && self.port == port
    }

    private static func normalized(_ host: String) -> String? {
        var name = host[...]
        if name.hasPrefix("["), name.hasSuffix("]"), name.contains(":") {
            name = name.dropFirst().dropLast()
        }
        guard !name.isEmpty, !name.contains(where: { $0.isWhitespace || "[]/?#@".contains($0) }) else {
            return nil
        }
        return name.lowercased()
    }
}
