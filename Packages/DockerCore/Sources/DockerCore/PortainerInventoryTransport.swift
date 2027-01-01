import Foundation
import os

public enum PortainerInventoryTransportError: Error, Equatable, Sendable {
    case invalidRequest
}

/// An isolated, system-trust HTTPS transport for one inventory server origin.
public final class PortainerInventoryTransport: Sendable {
    private let address: ServerAddress
    private let delegate = InventorySessionDelegate()
    private let session: URLSession

    public convenience init(address: ServerAddress) {
        self.init(address: address, configuration: nil)
    }

    init(address: ServerAddress, configuration: URLSessionConfiguration?) {
        self.address = address
        self.session = URLSession(configuration: .isolated(copying: configuration),
                                  delegate: delegate, delegateQueue: nil)
    }

    /// Suitable for the inventory client's `http` initializer.
    public func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        guard !delegate.isInvalidated else { throw CancellationError() }
        guard address.url.scheme?.lowercased() == "https",
              request.url?.scheme?.lowercased() == "https",
              request.httpMethod == "GET",
              request.httpBody == nil, request.httpBodyStream == nil,
              RedirectPolicy.allows(original: address.url, destination: request.url, invalidated: false) else {
            throw PortainerInventoryTransportError.invalidRequest
        }
        let result: (Data, URLResponse)
        do {
            result = try await session.data(for: request)
        } catch where delegate.isInvalidated {
            throw CancellationError()
        }
        guard !delegate.isInvalidated else { throw CancellationError() }
        return result
    }

    public func invalidate() {
        delegate.invalidate()
        session.getAllTasks { tasks in tasks.forEach { $0.cancel() } }
    }

    deinit {
        session.invalidateAndCancel()
    }
}

final class InventorySessionDelegate: NSObject, URLSessionTaskDelegate, Sendable {
    private let invalidated = OSAllocatedUnfairLock(initialState: false)

    var isInvalidated: Bool { invalidated.withLock { $0 } }

    func invalidate() { invalidated.withLock { $0 = true } }

    // A request can pass the initial guard just before invalidation.
    func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
        if isInvalidated { task.cancel() }
    }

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
