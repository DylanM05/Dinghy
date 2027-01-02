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
            if isContainerLogsURL(request.url!) {
                let (bytes, response) = try await session.bytes(for: request)
                defer { bytes.task.cancel() }
                guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                    guard !delegate.isInvalidated else { throw CancellationError() }
                    try Task.checkCancellation()
                    return (Data(), response)
                }
                var data = Data()
                for try await byte in bytes {
                    try Task.checkCancellation()
                    guard data.count < containerLogsByteLimit else {
                        throw ContainerLogsError.responseTooLarge
                    }
                    data.append(byte)
                }
                result = (data, response)
            } else {
                result = try await session.data(for: request)
            }
        } catch where delegate.isInvalidated {
            throw CancellationError()
        }
        guard !delegate.isInvalidated else { throw CancellationError() }
        return result
    }

    private func isContainerLogsURL(_ url: URL) -> Bool {
        let base = address.url.appendingPathComponent("api/endpoints").pathComponents
        let parts = url.pathComponents
        guard parts.count == base.count + 5, Array(parts.prefix(base.count)) == base else { return false }
        return parts[base.count + 1] == "docker" && parts[base.count + 2] == "containers"
            && parts[base.count + 4] == "logs"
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
