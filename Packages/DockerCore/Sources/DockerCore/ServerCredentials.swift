import Foundation

public struct ServerCredentials: Codable, Equatable, Sendable {
    var revision: UUID?
    public var apiKey: String?
    public var apiSecret: String?
    public var username: String?
    public var password: String?
    public var totpSecret: String?
    public var jwtToken: String?
    public var customHeaders: [String: String]
    public var tugtainerPassword: String?

    public init(
        apiKey: String? = nil,
        apiSecret: String? = nil,
        username: String? = nil,
        password: String? = nil,
        totpSecret: String? = nil,
        jwtToken: String? = nil,
        customHeaders: [String: String] = [:],
        tugtainerPassword: String? = nil
    ) {
        self.apiKey = apiKey
        self.apiSecret = apiSecret
        self.username = username
        self.password = password
        self.totpSecret = totpSecret
        self.jwtToken = jwtToken
        self.customHeaders = customHeaders
        self.tugtainerPassword = tugtainerPassword
    }

    public static let empty = ServerCredentials()
}

extension ServerCredentials: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public var description: String { "ServerCredentials(redacted)" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: [:]) }
}
