import Foundation
import MacselectModel
import MacselectTestSupport
import Testing

@Suite("ManualClock und EventSource")
struct TimingTests {
    @Test func sleeperWakesWhenClockAdvances() async throws {
        let clock = ManualClock()
        let target = clock.now.addingTimeInterval(60)
        let sleeper = Task { try await clock.sleep(until: target, tolerance: .seconds(1)) }
        while clock.pendingSleepers == 0 { await Task.yield() }
        clock.advance(by: 30)
        #expect(clock.pendingSleepers == 1)
        clock.advance(by: 30)
        try await sleeper.value
        #expect(clock.pendingSleepers == 0)
    }

    @Test func cancelledSleeperThrows() async {
        let clock = ManualClock()
        let sleeper = Task { try await clock.sleep(until: clock.now.addingTimeInterval(60), tolerance: .seconds(1)) }
        while clock.pendingSleepers == 0 { await Task.yield() }
        sleeper.cancel()
        let result = await sleeper.result
        #expect(throws: MacselectError.cancelled) { try result.get() }
    }

    @Test func eventSourceDeliversToSubscribers() async {
        let source = EventSource<Int>()
        let stream = source.stream()
        #expect(source.subscriberCount == 1)
        source.send(1)
        source.send(2)
        source.finish()
        var received: [Int] = []
        for await value in stream { received.append(value) }
        #expect(received == [1, 2])
    }

    @Test func testDirectoryIsRemovedAfterwards() async throws {
        let url = try await TestDirectory.with { url in
            try Data("x".utf8).write(to: url.appending(path: "f"))
            #expect(url.lastPathComponent.hasPrefix("macselect-test-"))
            return url
        }
        #expect(!FileManager.default.fileExists(atPath: url.path(percentEncoded: false)))
    }
}
