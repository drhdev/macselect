import Foundation
import Testing

@testable import MacselectModel

@Suite("Value coding")
struct ValueCodingTests {
    private func roundTrip<T: Codable & Equatable>(_ value: T) throws -> T {
        try JSONDecoder().decode(T.self, from: JSONEncoder().encode(value))
    }

    @Test(arguments: [Rule.Selection.all, .newest(3), .modifiedWithin(days: 14)])
    func selectionRoundTrip(_ selection: Rule.Selection) throws {
        #expect(try roundTrip(selection) == selection)
    }

    @Test(arguments: [Retention.keepAll, .keepOnlyLatest, .keepLast(2)])
    func retentionRoundTrip(_ retention: Retention) throws {
        #expect(try roundTrip(retention) == retention)
    }

    @Test func passwordRefRoundTrip() throws {
        #expect(try roundTrip(PasswordRef.default) == .default)
        let own = PasswordRef.collection(CollectionID())
        #expect(try roundTrip(own) == own)
        #expect(own.collectionVersion == 1)
        let newer = PasswordRef.collection(CollectionID(), version: 4)
        #expect(try roundTrip(newer) == newer)
        #expect(PasswordRef.default.collectionVersion == nil)
    }

    @Test("An own password ref without a version (older files) decodes as version 1")
    func passwordRefWithoutVersion() throws {
        let uuid = "6F1C2D3E-4A5B-4C6D-8E9F-0A1B2C3D4E5F"
        let old = try JSONDecoder().decode(PasswordRef.self, from: Data(#"{"collection":"\#(uuid)"}"#.utf8))
        let id = try #require(CollectionID(string: uuid))
        #expect(old == .collection(id, version: 1))
        let data = try JSONEncoder().encode(PasswordRef.collection(id, version: 2))
        #expect(String(decoding: data, as: UTF8.self).contains(#""version":2"#))
    }

    @Test(arguments: [
        Trigger.manual, .atLogin, .volumeMount(volumeUUID: "X"), .shareReachable(maxAgeDays: 7),
        .schedule(Schedule(frequency: .daily, time: TimeOfDay(hour: 8, minute: 5))),
        .schedule(Schedule(frequency: .monthly(day: 31), time: TimeOfDay(hour: 23, minute: 59), catchUp: false)),
    ])
    func triggerRoundTrip(_ trigger: Trigger) throws {
        #expect(try roundTrip(trigger) == trigger)
    }

    @Test func timeOfDayUsesTwoDigits() throws {
        let data = try JSONEncoder().encode(TimeOfDay(hour: 7, minute: 5))
        #expect(String(decoding: data, as: UTF8.self) == #""07:05""#)
    }

    @Test func invalidTimeIsRejected() {
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(TimeOfDay.self, from: Data(#""25:00""#.utf8))
        }
    }

    @Test func errorRoundTripAndMessage() throws {
        let error = MacselectError.insufficientSpace(volume: "KEY-01", missingBytes: 12_000_000_000)
        #expect(try roundTrip(error) == error)
        #expect(!String(localized: error.message).isEmpty)
        #expect(error.recovery != nil)
    }

    @Test func runOutcomeRoundTrip() throws {
        let outcome = RunOutcome.failed(.passwordMissing)
        #expect(try roundTrip(outcome) == outcome)
    }
}
