import Foundation
import MacselectModel
import MacselectPorts
import Security
import Testing

@testable import MacselectKeychain

@Suite struct KeychainQueryBuilderTests {
    let prefix = KeychainServicePrefix.test(UUID(uuidString: "00000000-0000-0000-0000-0000000000A6") ?? UUID())
    var builder: KeychainQueryBuilder { KeychainQueryBuilder(prefix: prefix) }

    // MARK: - Prefix

    @Test func prefixes() {
        #expect(KeychainServicePrefix.release.rawValue == "local.macselect")
        #expect(KeychainServicePrefix.development.rawValue == "local.macselect.dev")
        #expect(prefix.rawValue == "local.macselect.test.00000000-0000-0000-0000-0000000000A6")
        #expect(KeychainServicePrefix.test().rawValue.hasPrefix("local.macselect.test."))
        #expect(KeychainServicePrefix.test() != KeychainServicePrefix.test())
    }

    @Test(arguments: ["", " ", "local macselect", "local.macselect\n", "tab\there"])
    func invalidPrefixIsRejected(_ rawValue: String) {
        #expect(KeychainServicePrefix(rawValue: rawValue) == nil)
    }

    @Test func customPrefix() {
        #expect(KeychainServicePrefix(rawValue: "local.macselect.custom")?.description == "local.macselect.custom")
    }

    // MARK: - Image passwords

    @Test func defaultImagePasswordIdentity() throws {
        let query = try builder.identity(for: .imagePassword(.default, version: 3))
        #expect(query.count == 3)
        #expect(string(query, kSecClass) == kSecClassGenericPassword as String)
        #expect(string(query, kSecAttrService) == "\(prefix.rawValue).image-password")
        #expect(string(query, kSecAttrAccount) == "default.v3")
    }

    @Test func collectionImagePasswordAccount() throws {
        let id = try #require(CollectionID(string: "6F1C2D3E-4A5B-4C6D-8E9F-0A1B2C3D4E5F"))
        let query = try builder.identity(for: .imagePassword(.collection(id), version: 1))
        #expect(string(query, kSecAttrAccount) == "collection.6F1C2D3E-4A5B-4C6D-8E9F-0A1B2C3D4E5F.v1")
    }

    @Test func passwordVersionsAreSeparateItems() throws {
        let first = try builder.identity(for: .imagePassword(.default, version: 1))
        let second = try builder.identity(for: .imagePassword(.default, version: 2))
        #expect(string(first, kSecAttrAccount) != string(second, kSecAttrAccount))
    }

    @Test func prefixesAreSeparate() throws {
        let key = SecretKey.imagePassword(.default, version: 1)
        let release = try KeychainQueryBuilder(prefix: .release).identity(for: key)
        let test = try builder.identity(for: key)
        #expect(string(release, kSecAttrService) == "local.macselect.image-password")
        #expect(string(release, kSecAttrService) != string(test, kSecAttrService))
    }

    @Test func readQueryReturnsOneItemsData() throws {
        let query = try builder.readQuery(for: .imagePassword(.default, version: 1))
        #expect(query[kSecReturnData as String] as? Bool == true)
        #expect(string(query, kSecMatchLimit) == kSecMatchLimitOne as String)
        #expect(query[kSecValueData as String] == nil)
    }

    @Test func addAttributesContainSecretAndLabel() throws {
        let attributes = try builder.addAttributes(for: .imagePassword(.default, version: 2), secret: SecretData("pw"))
        #expect(attributes[kSecValueData as String] as? Data == Data("pw".utf8))
        let label = try #require(string(attributes, kSecAttrLabel))
        #expect(label.contains("version 2"))
        #expect(!label.contains("pw"))
        #expect(attributes[kSecReturnData as String] == nil)
    }

    @Test func updateAttributesContainOnlyTheSecret() {
        let attributes = builder.updateAttributes(secret: SecretData("new"))
        #expect(attributes.count == 1)
        #expect(attributes[kSecValueData as String] as? Data == Data("new".utf8))
    }

    @Test func deleteQueryIsTheIdentity() throws {
        let key = SecretKey.imagePassword(.default, version: 1)
        let delete = try builder.deleteQuery(for: key)
        #expect(delete.count == 3)
        #expect(delete[kSecReturnData as String] == nil)
        #expect(delete[kSecMatchLimit as String] == nil)
    }

    // MARK: - Network credentials

    @Test func smbCredentialIdentity() throws {
        let url = try #require(URL(string: "smb://NAS.local/backup/mac/"))
        let query = try builder.identity(for: .networkCredential(url: url, username: "enrico"))
        #expect(string(query, kSecClass) == kSecClassInternetPassword as String)
        #expect(string(query, kSecAttrSecurityDomain) == prefix.rawValue)
        #expect(string(query, kSecAttrServer) == "nas.local")
        #expect(string(query, kSecAttrProtocol) == kSecAttrProtocolSMB as String)
        #expect(string(query, kSecAttrPath) == "/backup/mac")
        #expect(string(query, kSecAttrAccount) == "enrico")
        #expect(query[kSecAttrPort as String] == nil)
        #expect(query[kSecAttrService as String] == nil)
    }

    @Test func credentialWithPortAndRootPath() throws {
        let url = try #require(URL(string: "smb://nas.local:4450/"))
        let query = try builder.identity(for: .networkCredential(url: url, username: "u"))
        #expect(query[kSecAttrPort as String] as? Int == 4450)
        #expect(query[kSecAttrPath as String] == nil)
    }

    @Test func afpAndNfsProtocols() throws {
        let afp = try #require(URL(string: "afp://nas.local/share"))
        let nfs = try #require(URL(string: "nfs://nas.local/volume1/backup"))
        #expect(try NetworkShare(url: afp).securityProtocol == kSecAttrProtocolAFP as String)
        #expect(try NetworkShare(url: nfs).securityProtocol == nil)
        let query = try builder.identity(for: .networkCredential(url: nfs, username: "u"))
        #expect(query[kSecAttrProtocol as String] == nil)
    }

    @Test func percentEncodedPathIsDecoded() throws {
        let url = try #require(URL(string: "smb://nas.local/Back%20up"))
        #expect(try NetworkShare(url: url).path == "/Back up")
    }

    @Test func urlWithoutHostIsRejected() throws {
        let url = try #require(URL(string: "smb:/backup"))
        #expect(throws: MacselectError.keychainFailed(status: errSecParam)) {
            try builder.identity(for: .networkCredential(url: url, username: "u"))
        }
    }

    @Test func networkLabelHasNoSecretOrUser() throws {
        let url = try #require(URL(string: "smb://nas.local/backup"))
        let attributes = try builder.addAttributes(
            for: .networkCredential(url: url, username: "enrico"), secret: SecretData("hunter2"))
        let label = try #require(string(attributes, kSecAttrLabel))
        #expect(label == "macselect network share smb://nas.local/backup")
    }

    // MARK: - Helpers

    private func string(_ dictionary: [String: Any], _ key: CFString) -> String? {
        dictionary[key as String] as? String
    }
}
