import Observation

/// State for an explicitly requested, replaceable activity snapshot.
@Observable @MainActor
public final class ActivityLoadState<Value: Sendable> {
    public private(set) var value: Value?
    public private(set) var loading = false
    public private(set) var failed = false
    private var generation = 0

    public init() {}

    public func load(_ fetch: @Sendable () async throws -> Value,
                     combine: (Value?, Value) -> Value = { _, value in value }) async {
        guard !Task.isCancelled else { return }
        generation += 1
        let request = generation
        loading = true
        failed = false
        defer { if generation == request { loading = false } }
        do {
            let result = try await fetch()
            try Task.checkCancellation()
            guard generation == request else { return }
            value = combine(value, result)
        } catch {
            guard generation == request, !Task.isCancelled, !(error is CancellationError) else { return }
            failed = true
        }
    }

    public func cancel() {
        generation += 1
        loading = false
    }
}
