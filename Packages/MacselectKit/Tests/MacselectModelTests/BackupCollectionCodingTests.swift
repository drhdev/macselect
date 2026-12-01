import Foundation
import Testing

@testable import MacselectModel

@Suite("BackupCollection coding")
struct BackupCollectionCodingTests {
    private func decodeExample() throws -> BackupCollection {
        try JSONDecoder().decode(BackupCollection.self, from: Data(ConceptExampleFixture.json.utf8))
    }

    @Test func decodesConceptExample() throws {
        let collection = try decodeExample()
        #expect(collection.name == "Passwörter & Schlüssel")
        #expect(collection.tree.count == 3)
        #expect(collection.layout.rootDrop == .flat)
        #expect(collection.action.verification == .full)
        #expect(collection.action.password == .default)
        #expect(collection.action.compression == .automatic)

        guard case .folder(let passwords) = collection.tree[0], case .rule(let rule) = passwords.children.first else {
            Issue.record("Expected a folder with a rule")
            return
        }
        #expect(rule.label == "Enpass-Export")
        #expect(rule.rule.source.path == "~/Documents/Enpass Exports")
        #expect(rule.rule.selection == .newest(1))
        #expect(rule.rule.maxAgeDays == 30)
        #expect(rule.rule.patterns == ["*.json", "*.csv"])
    }

    @Test func decodesDestinationsAndTriggers() throws {
        let collection = try decodeExample()
        #expect(collection.destinations.count == 2)
        #expect(collection.destinations[0].networkProtocol == .smb)
        #expect(collection.destinations[0].retention == .keepLast(5))
        guard case .removableVolume(_, let subfolder, let eject) = collection.destinations[1].kind else {
            Issue.record("Expected a removable volume")
            return
        }
        #expect(subfolder == "macselect")
        #expect(eject)
        #expect(
            collection.triggers.first
                == .schedule(Schedule(frequency: .weekly(weekday: 7), time: TimeOfDay(hour: 20, minute: 0))))
    }

    @Test func roundTripKeepsEverything() throws {
        let original = try decodeExample()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let decoded = try JSONDecoder().decode(BackupCollection.self, from: encoder.encode(original))
        #expect(decoded == original)
    }

    @Test func missingNodeIDsAreStableAfterFirstSave() throws {
        let first = try decodeExample()
        let data = try JSONEncoder().encode(first)
        let second = try JSONDecoder().decode(BackupCollection.self, from: data)
        #expect(first.tree.map(\.id) == second.tree.map(\.id))
    }

    @Test func rejectsNewerSchemaVersion() {
        let json = #"{"schemaVersion": 99, "id": "6F1C2B3A-0000-4000-8000-000000000001", "name": "X"}"#
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(BackupCollection.self, from: Data(json.utf8))
        }
    }

    @Test func minimalCollectionGetsDefaults() throws {
        let json = #"{"id": "6F1C2B3A-0000-4000-8000-000000000001", "name": "Minimal"}"#
        let collection = try JSONDecoder().decode(BackupCollection.self, from: Data(json.utf8))
        #expect(collection.tree.isEmpty)
        #expect(collection.triggers == [.manual])
        #expect(collection.action == Action())
    }
}
