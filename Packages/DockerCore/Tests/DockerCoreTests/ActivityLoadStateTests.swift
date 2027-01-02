@testable import DockerCore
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

@Test @MainActor func metricsUseConsecutiveSuccessfulSamples() async {
    let state = ActivityLoadState<ContainerMetricsSnapshot>()
    let first = DemoActivity.metrics(after: 0)
    let second = DemoActivity.metrics(after: 2)
    let third = ContainerStats(
        cpuPercent: nil, memoryUsageBytes: nil, memoryLimitBytes: 0,
        capturedAt: second.capturedAt.addingTimeInterval(2),
        networkRxBytes: second.networkRxBytes, networkTxBytes: nil,
        blockReadBytes: nil, blockWriteBytes: 0
    )
    func combine(_ previous: ContainerMetricsSnapshot?, _ current: ContainerMetricsSnapshot) -> ContainerMetricsSnapshot {
        ContainerMetricsSnapshot(stats: current.stats, previous: previous)
    }
    await state.load({ ContainerMetricsSnapshot(stats: first) }, combine: combine)
    #expect(state.value?.rates == nil)
    await state.load({ throw TestFailure() }, combine: combine)
    #expect(state.failed)
    #expect(state.value?.stats == first)
    await state.load({ ContainerMetricsSnapshot(stats: second) }, combine: combine)
    #expect(state.value?.rates?.networkRxPerSecond == 128_000)
    #expect(state.value?.rates?.blockWritePerSecond == 16_000)
    await state.load({ ContainerMetricsSnapshot(stats: third) }, combine: combine)
    #expect(state.value?.stats == third)
    #expect(state.value?.rates?.networkRxPerSecond == 0)
    #expect(state.value?.rates?.blockWritePerSecond == nil)
}
