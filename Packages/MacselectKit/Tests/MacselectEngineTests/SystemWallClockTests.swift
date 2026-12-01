import Foundation
import MacselectModel
import Testing

@testable import MacselectEngine

@Suite("SystemWallClock")
struct SystemWallClockTests {
    @Test func pastDateReturnsImmediately() async throws {
        try await SystemWallClock().sleep(until: .distantPast, tolerance: .seconds(1))
    }

    @Test func cancellationThrowsCancelled() async {
        let task = Task {
            try await SystemWallClock().sleep(until: Date().addingTimeInterval(3600), tolerance: .seconds(1))
        }
        task.cancel()
        let result = await task.result
        #expect(throws: MacselectError.cancelled) { try result.get() }
    }

    @Test func toleranceIsAtLeastTenPercentAndOneSecond() {
        #expect(SystemWallClock.effectiveTolerance(.zero, interval: 2) == .seconds(1))
        #expect(SystemWallClock.effectiveTolerance(.zero, interval: 100) == .seconds(10))
        #expect(SystemWallClock.effectiveTolerance(.seconds(30), interval: 100) == .seconds(30))
    }

    @Test func toleranceIsCappedForLongWaits() {
        let week: TimeInterval = 7 * 24 * 3600
        #expect(SystemWallClock.effectiveTolerance(.zero, interval: week) == SystemWallClock.maximumTolerance)
        #expect(SystemWallClock.effectiveTolerance(.seconds(600), interval: 100) == SystemWallClock.maximumTolerance)
    }
}
