public enum ServerBackendType: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case portainer
    case dockge
    case dockhand
    case komodo
    case directDocker
    case demo

    public var id: String { rawValue }

    public var defaultAuthMethod: AuthMethod {
        switch self {
        case .portainer: .apiKey
        case .dockge: .usernamePassword
        case .dockhand: .apiKey
        case .komodo: .komodoKeySecret
        case .directDocker, .demo: .none
        }
    }

    public static var configurableCases: [ServerBackendType] {
        [.portainer, .dockge, .dockhand, .komodo, .directDocker]
    }
}

public enum AuthMethod: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case none
    case apiKey
    case usernamePassword
    case komodoKeySecret
    case customHeaders

    public var id: String { rawValue }
}
