import Foundation
import Testing

@testable import MacselectHelperProtocol

@Suite("CodeSigningRequirement")
struct CodeSigningRequirementTests {
    private let leaf = String(repeating: "ab", count: 20)
    private let hash = String(repeating: "0f", count: 20)

    @Test func pinsTheLeafCertificate() {
        let requirement = CodeSigningRequirement.make(
            identifiers: ["local.macselect.app", "local.macselect.cli"], leafCertificateSHA1: leaf, cdHashes: [hash])
        #expect(
            requirement
                == "(identifier \"local.macselect.app\" or identifier \"local.macselect.cli\") and certificate leaf = H\"\(leaf)\""
        )
    }

    @Test func pinsCodeDirectoryHashesForAdHocBuilds() {
        let requirement = CodeSigningRequirement.make(
            identifiers: ["local.macselect.helper.dev"], leafCertificateSHA1: nil, cdHashes: [hash, hash])
        #expect(
            requirement == "identifier \"local.macselect.helper.dev\" and (cdhash H\"\(hash)\" or cdhash H\"\(hash)\")")
    }

    @Test func failsClosed() {
        #expect(
            CodeSigningRequirement.make(identifiers: ["local.macselect.app"], leafCertificateSHA1: nil, cdHashes: [])
                == nil)
        #expect(CodeSigningRequirement.make(identifiers: [], leafCertificateSHA1: leaf, cdHashes: []) == nil)
        #expect(
            CodeSigningRequirement.make(identifiers: ["a\" or anchor apple"], leafCertificateSHA1: leaf, cdHashes: [])
                == nil)
        #expect(CodeSigningRequirement.make(identifiers: ["a"], leafCertificateSHA1: "XYZ", cdHashes: []) == nil)
        #expect(CodeSigningRequirement.make(identifiers: ["a"], leafCertificateSHA1: nil, cdHashes: ["12"]) == nil)
    }

    @Test func requirementParsesWithTheSecurityFramework() throws {
        let text = try #require(
            CodeSigningRequirement.make(identifiers: ["local.macselect.app"], leafCertificateSHA1: leaf, cdHashes: []))
        #expect(Self.compiles(text))
        let adHoc = try #require(
            CodeSigningRequirement.make(
                identifiers: ["local.macselect.app.dev"], leafCertificateSHA1: nil, cdHashes: [hash]))
        #expect(Self.compiles(adHoc))
    }

    /// Only parses the text (`SecRequirementCreateWithString`); touches nothing in the system.
    private static func compiles(_ text: String) -> Bool {
        var requirement: SecRequirement?
        return SecRequirementCreateWithString(text as CFString, SecCSFlags(), &requirement) == errSecSuccess
            && requirement != nil
    }
}
