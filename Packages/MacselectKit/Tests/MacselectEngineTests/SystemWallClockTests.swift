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
}
