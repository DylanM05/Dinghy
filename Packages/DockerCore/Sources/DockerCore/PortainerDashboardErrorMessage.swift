import Foundation

/// A fixed, non-sensitive message suitable for displaying a dashboard failure.
public enum PortainerDashboardErrorMessage {
    public static func message(for error: Error) -> String {
        if let error = error as? PortainerInventoryConfigurationError {
            switch error {
            case .insecureAddress: return "Enter an HTTPS address."
            case .invalidAPIKey: return "Enter a valid API key without spaces."
            }
        }
        if let error = error as? PortainerInventoryHTTPError {
            switch error {
            case .authenticationFailed: return "Authentication failed. Check your API key and try again."
            case .redirect: return "The server redirected the request. Check the address and try again."
            case .nonHTTPResponse, .serverError: return "Portainer could not complete the request. Try again."
            }
        }
        if error is DecodingError {
            return "Portainer returned an unexpected response."
        }
        return "Could not connect to Portainer. Check the address and try again."
    }
}
