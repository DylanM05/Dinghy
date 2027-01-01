import Foundation

public enum PortainerInventoryTransportError: Error, Equatable, Sendable {
    case invalidRequest
}

/// An isolated, system-trust HTTPS transport for one inventory server origin.
public final class PortainerInventoryTransport: Sendable {
    private let address: ServerAddress
    private let session: URLSession

    public convenience init(address: ServerAddress) {
        self.init(address: address, configuration: nil)
    }

    init(address: ServerAddress, configuration: URLSessionConfiguration?) {
        self.address = address
        self.session = URLSession(configuration: .isolated(copying: configuration),
                                  delegate: InventoryRedirectDelegate(), delegateQueue: nil)
    }

    /// Suitable for the inventory client's `http` initializer.
    public func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        guard address.url.scheme?.lowercased() == "https",
              request.url?.scheme?.lowercased() == "https",
              request.httpMethod == "GET",
              request.httpBody == nil, request.httpBodyStream == nil,
              RedirectPolicy.allows(original: address.url, destination: request.url, invalidated: false) else {
            throw PortainerInventoryTransportError.invalidRequest
        }
        return try await session.data(for: request)
    }

    public func invalidate() {
        session.invalidateAndCancel()
    }

    deinit {
        session.invalidateAndCancel()
    }
}

final class InventoryRedirectDelegate: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
