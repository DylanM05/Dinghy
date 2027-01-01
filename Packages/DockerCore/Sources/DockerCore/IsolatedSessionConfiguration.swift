import Foundation

extension URLSessionConfiguration {
    /// Creates a configuration for one server without changing the caller's settings.
    static func isolated(
        copying template: URLSessionConfiguration? = nil,
        timeout: TimeInterval = 15
    ) -> URLSessionConfiguration {
        let config = (template?.copy() as? URLSessionConfiguration) ?? .ephemeral
        if template == nil || config.timeoutIntervalForRequest == URLSessionConfiguration.default.timeoutIntervalForRequest {
            config.timeoutIntervalForRequest = timeout
        }
        config.waitsForConnectivity = false

        // Cookies can cross server profiles, and cached requests can contain API keys.
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return config
    }
}
