@testable import DockerCore
import Foundation
import Testing

private func sample(_ time: TimeInterval, rx: UInt64? = 0, tx: UInt64? = 0,
                    read: UInt64? = 0, write: UInt64? = 0) -> ContainerStats {
    ContainerStats(cpuPercent: nil, memoryUsageBytes: nil, memoryLimitBytes: 0,
                   capturedAt: Date(timeIntervalSinceReferenceDate: time),
                   networkRxBytes: rx, networkTxBytes: tx, blockReadBytes: read, blockWriteBytes: write)
}

@Test func ratesUseCounterDeltasAndElapsedSeconds() {
    let rates = ContainerRates.between(sample(0, rx: 10, tx: 20, read: 30, write: 40),
                                       sample(2, rx: 30, tx: 24, read: 30, write: 50))
    #expect(rates.networkRxPerSecond == 10)
    #expect(rates.networkTxPerSecond == 2)
    #expect(rates.blockReadPerSecond == 0)
    #expect(rates.blockWritePerSecond == 5)
}

@Test func ratesHandleMissingCountersAndResetsIndependently() {
    let rates = ContainerRates.between(sample(0, rx: nil, tx: 10, read: 20, write: 1),
                                       sample(1, rx: 2, tx: nil, read: 19, write: 3))
    #expect(rates.networkRxPerSecond == nil)
    #expect(rates.networkTxPerSecond == nil)
    #expect(rates.blockReadPerSecond == nil)
    #expect(rates.blockWritePerSecond == 2)
}

@Test func ratesRejectInvalidIntervals() {
    for end in [0.0, -1.0, .infinity, -.infinity, .nan] {
        let rates = ContainerRates.between(sample(0), sample(end, rx: 1, tx: 1, read: 1, write: 1))
        #expect(rates.networkRxPerSecond == nil && rates.networkTxPerSecond == nil)
        #expect(rates.blockReadPerSecond == nil && rates.blockWritePerSecond == nil)
    }
    let overflow = ContainerRates.between(sample(0), sample(Double.leastNonzeroMagnitude, rx: .max))
    #expect(overflow.networkRxPerSecond == nil)
}

@Test func ratesSubtractLargeCountersBeforeConversion() {
    let rates = ContainerRates.between(sample(0, rx: UInt64.max - 3), sample(2, rx: .max))
    #expect(rates.networkRxPerSecond == 1.5)
}
