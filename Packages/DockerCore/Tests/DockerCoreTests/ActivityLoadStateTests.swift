import DockerCore
import Testing

private actor DelayedActivity {
    private var continuation: CheckedContinuation<Int, Never>?
    func fetch() async -> Int { await withCheckedContinuation { continuation = $0 } }
    func started() -> Bool { continuation != nil }
    func finish() { continuation?.resume(returning: 1); continuation = nil }
}

@Test @MainActor func activityLoadingRetryAndStaleCompletion() async {
    let state = ActivityLoadState<Int>()
    let delayed = DelayedActivity()
    let old = Task { await state.load { await delayed.fetch() } }
    while !(await delayed.started()) { await Task.yield() }
    #expect(state.loading)
    await state.load { 2 }
    #expect(state.value == 2)
    await delayed.finish()
    await old.value
    #expect(state.value == 2)
    #expect(!state.loading)
    await state.load { throw TestFailure() }
    #expect(state.failed)
    #expect(state.value == 2)
    await state.load { 3 }
    #expect(!state.failed)
    #expect(state.value == 3)
}

@Test @MainActor func activityCancellationInvalidatesCompletion() async {
    let state = ActivityLoadState<Int>()
    let delayed = DelayedActivity()
    let task = Task { await state.load { await delayed.fetch() } }
    while !(await delayed.started()) { await Task.yield() }
    state.cancel()
    task.cancel()
    await delayed.finish()
    await task.value
    #expect(state.value == nil)
    #expect(!state.loading)
    #expect(!state.failed)
}

private struct TestFailure: Error {}
