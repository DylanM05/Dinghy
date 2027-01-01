import Foundation

enum RedirectPolicy {
    /// Compare every hop with the original request before forwarding headers or a login body.
    static func allows(original: URL?, destination: URL?, invalidated: Bool) -> Bool {
        guard !invalidated, let original, let destination,
              let source = origin(original), let target = origin(destination) else { return false }
        return source == target
    }

    private struct Origin: Equatable {
        let secure: Bool
        let host: String
        let port: Int
    }

    private static func origin(_ url: URL) -> Origin? {
        let secure: Bool
        switch url.scheme?.lowercased() {
        case "https", "wss": secure = true
        case "http", "ws": secure = false
        default: return nil
        }

        // Rebuilding URLComponents can erase an explicit empty port. Keep the raw authority.
        let raw = url.absoluteString
        guard let separator = raw.range(of: "://"), separator.lowerBound == raw.firstIndex(of: ":") else {
            return nil
        }
        let authority = raw[separator.upperBound...].prefix { !"/?#".contains($0) }
        let scheme = secure ? "https" : "http"
        guard let address = ServerAddress("\(scheme)://\(authority)")?.url,
              let host = address.host else { return nil }
        return Origin(secure: secure, host: host.lowercased(), port: address.port ?? (secure ? 443 : 80))
    }
}
