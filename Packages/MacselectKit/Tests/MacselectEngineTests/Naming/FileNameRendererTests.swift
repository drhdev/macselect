import Foundation
import MacselectModel
import MacselectPorts
import Testing

@testable import MacselectEngine

@Suite("FileNameRenderer")
struct FileNameRendererTests {
    let renderer = FileNameRenderer()

    /// 30.11.2026 20:05:09 UTC
    static let date = Date(timeIntervalSince1970: 1_796_069_109)

    static func context(
        collection: String = "Passwords & Keys", counter: Int = 7, host: String = "Enricos MacBook",
        timeZone: TimeZone = .gmt
    ) -> FileNameContext {
        FileNameContext(collectionName: collection, date: date, counter: counter, hostName: host, timeZone: timeZone)
    }

    // MARK: - Rendering

    @Test func defaultTemplate() {
        #expect(
            renderer.render(Action.defaultFileNameTemplate, context: Self.context())
                == "Passwords & Keys_2026-11-30_20-05.dmg")
    }

    @Test func allPlaceholders() {
        let name = renderer.render(
            "{host}-{collection}-{counter}-{date:yyyyMMdd'T'HHmmss}.dmg", context: Self.context())
        #expect(name == "Enricos MacBook-Passwords & Keys-7-20261130T200509.dmg")
    }

    @Test func placeholdersAreCaseInsensitive() {
        #expect(
            renderer.render("{Collection}_{DATE}.dmg", context: Self.context())
                == "Passwords & Keys_2026-11-30_20-05.dmg")
    }

    @Test func counterWidthPadsWithZeros() {
        #expect(renderer.render("{counter:4}.dmg", context: Self.context(counter: 42)) == "0042.dmg")
        #expect(renderer.render("{counter:2}.dmg", context: Self.context(counter: 12345)) == "12345.dmg")
    }

    @Test func dateUsesContextTimeZone() throws {
        let berlin = try #require(TimeZone(identifier: "Europe/Berlin"))
        #expect(renderer.render("{date:HH-mm}.dmg", context: Self.context(timeZone: berlin)) == "21-05.dmg")
    }

    @Test func unknownPlaceholderStaysLiteral() {
        #expect(renderer.render("{collection}_{nope}.dmg", context: Self.context()) == "Passwords & Keys_{nope}.dmg")
        #expect(renderer.render("{collection.dmg", context: Self.context()) == "{collection.dmg")
    }

    @Test func forbiddenCharactersInValuesAreReplaced() {
        let context = Self.context(collection: "Keys/Certs: \"2026\"", host: "a\\b")
        #expect(renderer.render("{collection}@{host}.dmg", context: context) == "Keys-Certs- -2026-@a-b.dmg")
    }

    @Test func slashesInDatePatternAreReplaced() {
        #expect(renderer.render("{date:yyyy/MM/dd}.dmg", context: Self.context()) == "2026-11-30.dmg")
    }

    // MARK: - Validation

    @Test(arguments: [
        Action.defaultFileNameTemplate, "{collection}.dmg", "{counter:3}_{host}.dmg", "{date}.dmg", "backup.dmg",
    ])
    func validTemplates(template: String) {
        #expect(renderer.validate(template) == nil)
    }

    @Test(arguments: [
        "", "   ", "{collection", "collection}", "{{date}}", "{foo}.dmg", "{counter:0}", "{counter:x}", "{date:}",
    ])
    func invalidTemplates(template: String) {
        guard case .invalidFileNameTemplate(let reason) = renderer.validate(template) else {
            Issue.record("expected a validation error for \(template)")
            return
        }
        #expect(!reason.isEmpty)
    }

    // MARK: - Recognizing own files

    @Test func renderedNamesMatchTheirTemplate() {
        let template = Action.defaultFileNameTemplate
        let name = renderer.render(template, context: Self.context())
        #expect(renderer.matches(name, template: template, collectionName: "Passwords & Keys", hostName: "x"))
        #expect(
            renderer.matches(
                "passwords & keys_2025-01-02_03-04.DMG", template: template, collectionName: "Passwords & Keys",
                hostName: "x"))
    }

    @Test func foreignNamesDoNotMatch() {
        let template = Action.defaultFileNameTemplate
        let match = { (name: String) in
            renderer.matches(name, template: template, collectionName: "Passwords & Keys", hostName: "x")
        }
        #expect(!match("Documents_2026-11-30_20-05.dmg"))
        #expect(!match("Passwords & Keys_2026-11-30_20-05.dmg.partial"))
        #expect(!match("Passwords & Keys.dmg"))
        #expect(!match("Holiday.jpg"))
    }

    @Test func matchingUsesSanitizedCollectionAndCounterDigits() {
        let template = "{collection}-{counter:3}.dmg"
        let name = renderer.render(template, context: Self.context(collection: "A/B", counter: 9))
        #expect(name == "A-B-009.dmg")
        #expect(renderer.matches(name, template: template, collectionName: "A/B", hostName: ""))
        #expect(!renderer.matches("A-B-x.dmg", template: template, collectionName: "A/B", hostName: ""))
        #expect(!renderer.matches(name, template: "{foo}", collectionName: "A/B", hostName: ""))
    }
}
