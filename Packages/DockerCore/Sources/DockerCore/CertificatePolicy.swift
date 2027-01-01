/// Chooses how to handle a server trust challenge before any credentials are sent.
enum CertificatePolicy {
    enum Decision: Equatable, Sendable {
        case cancel
        case useAcceptedCertificate
        /// Keep the leaf for review only if system trust fails.
        case systemDefault(presentedForReview: ServerCertificate?)
        /// Stop the connection even if the system trusts the replacement.
        case rejectReplacement(ServerCertificate)
    }

    static func decide(
        invalidated: Bool,
        reviewEnabled: Bool,
        host: String,
        port: Int,
        accepted: ServerCertificate?,
        presented: ServerCertificate?
    ) -> Decision {
        guard !invalidated else { return .cancel }
        guard reviewEnabled else { return .systemDefault(presentedForReview: nil) }
        if let presented, !presented.matches(tlsHost: host, port: port) {
            return .cancel
        }
        guard let accepted, accepted.matches(tlsHost: host, port: port) else {
            return .systemDefault(presentedForReview: presented)
        }
        guard let presented else { return .cancel }
        return presented == accepted ? .useAcceptedCertificate : .rejectReplacement(presented)
    }
}
